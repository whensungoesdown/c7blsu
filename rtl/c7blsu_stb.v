//
// c7blsu_stb: store buffer of the LSU
//
// Stores are pushed in LS2, after address translation, so an entry holds a
// physical address and is not affected by later TLB or CSR changes. The
// entries are kept in program order (entry 0 is the oldest) and written to
// the BIU one at a time from entry 0. An entry is freed by the B response
// (write done or write fault), not by the AW/W ack: AXI does not order a
// read behind a write whose response has not come back, so a load must see
// the store in the STB until then.
//
// The STB is never flushed. Every entry is a retired store and is written
// to memory whatever happens in the pipeline.
//
// Load check (LS2): an entry hits a load when it writes at least one byte
// the load reads (same 8-byte word, overlapping strobes). If the youngest
// hitting entry writes all bytes of the load, its data can be forwarded;
// otherwise the load has to wait until the hitting entries are written.
//
// A write fault (non-OKAY B response) cannot be reported on its store, which
// has already finished. The entry is dropped and a sticky error is set with
// the virtual address of the store; the error is raised as an interrupt
// (asynchronous abort) and read and cleared by software through the STBERR
// CSR. If more faults come before it is cleared, the first address is kept
// and the overflow bit is set.
//
// A strongly-ordered store is marked (so). The LSU keeps it in LS2 until its
// entry is popped, so its write result is reported precisely on the store
// itself (stb_lsu_so_done / stb_lsu_so_fault) and does not set the sticky
// error.
//
//   push                : _-_________________
//   v_q[0]              : __----------------_
//   issue_start         : __-________________
//   biu_wr_req_q        : ___----____________
//   biu_stb_wr_ack      : ______-____________
//   biu_stb_wr_fin      : ________________-__   (B response, entry popped)
//
module c7blsu_stb #(
   parameter DEPTH = 4
)(
   input              clk,
   input              resetn,

   // push, LS2
   input              lsu_stb_push_ls2,
   input  [31:0]      lsu_stb_paddr_ls2,
   input  [31:0]      lsu_stb_vaddr_ls2,
   input  [63:0]      lsu_stb_data_ls2,   // byte lanes as on the BIU
   input  [7:0]       lsu_stb_strb_ls2,
   input              lsu_stb_so_ls2,     // strongly-ordered store

   output             stb_lsu_full,
   output             stb_lsu_empty,

   // load check, LS2
   input  [31:0]      lsu_stb_ld_paddr_ls2,
   input  [7:0]       lsu_stb_ld_mask_ls2,  // bytes read by the load
   output             stb_lsu_ld_hit_ls2,
   output             stb_lsu_ld_fwd_ls2,
   output [63:0]      stb_lsu_ld_data_ls2,

   // a strongly-ordered entry was popped (its B response), and it faulted
   output             stb_lsu_so_done,
   output             stb_lsu_so_fault,

   // write fault of a buffered store (sticky until cleared)
   output             stb_lsu_err,
   output             stb_lsu_err_ovf,
   output [31:0]      stb_lsu_err_vaddr,
   input              lsu_stb_err_clr,

   // BIU write
   output             stb_biu_wr_req,
   output [31:0]      stb_biu_wr_addr,
   output [63:0]      stb_biu_wr_data,
   output [7:0]       stb_biu_wr_strb,
   input              biu_stb_wr_ack,
   input              biu_stb_wr_fin,
   input              biu_stb_wr_fault
);

   wire [DEPTH-1:0]    v_q;
   wire [DEPTH*32-1:0] paddr_q;
   wire [DEPTH*32-1:0] vaddr_q;
   wire [DEPTH*64-1:0] data_q;
   wire [DEPTH*8-1:0]  strb_q;
   wire [DEPTH-1:0]    so_q;

   wire                iss_q;        // entry 0 has been sent to the BIU
   wire                biu_wr_req_q;

   assign stb_lsu_empty = ~v_q[0];
   assign stb_lsu_full  = v_q[DEPTH-1];

   //
   // BIU write, from entry 0
   //

   // One write is outstanding at a time: entry 0 is issued once and popped
   // by its B response, then the next entry moves to entry 0.
   wire issue_start = v_q[0] & ~iss_q;
   wire pop         = v_q[0] & iss_q & (biu_stb_wr_fin | biu_stb_wr_fault);

   // Request held from the cycle after issue_start until the ack (option 2
   // of the LSU read request, see c7blsu.v)
   wire biu_wr_req_in = ~biu_stb_wr_ack & (issue_start | biu_wr_req_q);

   dffrl_ns #(1) biu_wr_req_reg (
      .din   (biu_wr_req_in),
      .clk   (clk),
      .rst_l (resetn),
      .q     (biu_wr_req_q));

   dffrl_ns #(1) iss_reg (
      .din   (~pop & (iss_q | issue_start)),
      .clk   (clk),
      .rst_l (resetn),
      .q     (iss_q));

   assign stb_biu_wr_req  = biu_wr_req_q;
   assign stb_biu_wr_addr = paddr_q[31:0];
   assign stb_biu_wr_data = data_q[63:0];
   assign stb_biu_wr_strb = strb_q[7:0];

   //
   // Entries: shift down by one on a pop, push into the first free entry
   //

   // The payload shifts only if another entry follows, so when the last
   // entry is popped the (idle) BIU write port keeps showing the last write.
   wire shift = pop & v_q[1];

   wire [DEPTH-1:0]    v_sh     = pop   ? {1'b0,  v_q[DEPTH-1:1]}         : v_q;
   wire [DEPTH*32-1:0] paddr_sh = shift ? {32'b0, paddr_q[DEPTH*32-1:32]} : paddr_q;
   wire [DEPTH*32-1:0] vaddr_sh = shift ? {32'b0, vaddr_q[DEPTH*32-1:32]} : vaddr_q;
   wire [DEPTH*64-1:0] data_sh  = shift ? {64'b0, data_q[DEPTH*64-1:64]}  : data_q;
   wire [DEPTH*8-1:0]  strb_sh  = shift ? {8'b0,  strb_q[DEPTH*8-1:8]}    : strb_q;
   wire [DEPTH-1:0]    so_sh    = shift ? {1'b0,  so_q[DEPTH-1:1]}         : so_q;

   // The valid entries are always 0..n-1, so the first free one is the
   // lowest invalid entry. The LSU pushes only when the STB is not full.
   wire [DEPTH-1:0] first_free = ~v_sh & {v_sh[DEPTH-2:0], 1'b1};
   wire [DEPTH-1:0] wr_slot    = {DEPTH{lsu_stb_push_ls2}} & first_free;

   wire [DEPTH*32-1:0] paddr_in;
   wire [DEPTH*32-1:0] vaddr_in;
   wire [DEPTH*64-1:0] data_in;
   wire [DEPTH*8-1:0]  strb_in;
   wire [DEPTH-1:0]    so_in;

   genvar g;
   generate
      for (g = 0; g < DEPTH; g = g + 1) begin : entry
         assign paddr_in[g*32 +: 32] = wr_slot[g] ? lsu_stb_paddr_ls2 : paddr_sh[g*32 +: 32];
         assign vaddr_in[g*32 +: 32] = wr_slot[g] ? lsu_stb_vaddr_ls2 : vaddr_sh[g*32 +: 32];
         assign data_in[g*64 +: 64]  = wr_slot[g] ? lsu_stb_data_ls2  : data_sh[g*64 +: 64];
         assign strb_in[g*8 +: 8]    = wr_slot[g] ? lsu_stb_strb_ls2  : strb_sh[g*8 +: 8];
         assign so_in[g]             = wr_slot[g] ? lsu_stb_so_ls2    : so_sh[g];
      end
   endgenerate

   dffrl_ns #(DEPTH) v_reg (
      .din   (v_sh | wr_slot),
      .clk   (clk),
      .rst_l (resetn),
      .q     (v_q));

   dff_ns #(DEPTH*32) paddr_reg (
      .din   (paddr_in),
      .clk   (clk),
      .q     (paddr_q));

   dff_ns #(DEPTH*32) vaddr_reg (
      .din   (vaddr_in),
      .clk   (clk),
      .q     (vaddr_q));

   dff_ns #(DEPTH*64) data_reg (
      .din   (data_in),
      .clk   (clk),
      .q     (data_q));

   dff_ns #(DEPTH*8) strb_reg (
      .din   (strb_in),
      .clk   (clk),
      .q     (strb_q));

   dff_ns #(DEPTH) so_reg (
      .din   (so_in),
      .clk   (clk),
      .q     (so_q));

   //
   // Load check
   //

   wire [DEPTH-1:0] hit;    // entry writes a byte of the load
   wire [DEPTH-1:0] cover;  // entry writes all bytes of the load

   generate
      for (g = 0; g < DEPTH; g = g + 1) begin : ld_cmp
         wire [7:0] ovl = strb_q[g*8 +: 8] & lsu_stb_ld_mask_ls2;

         assign hit[g]   = v_q[g] & (paddr_q[g*32+3 +: 29] == lsu_stb_ld_paddr_ls2[31:3]) & (|ovl);
         assign cover[g] = (ovl == lsu_stb_ld_mask_ls2);
      end
   endgenerate

   // youngest hitting entry: the highest hitting index
   reg [DEPTH-1:0] youngest;
   reg [63:0]      fwd_data;
   reg             seen;
   integer         i;

   always @(*) begin
      seen     = 1'b0;
      youngest = {DEPTH{1'b0}};
      fwd_data = 64'b0;
      for (i = DEPTH-1; i >= 0; i = i - 1) begin
         youngest[i] = hit[i] & ~seen;
         seen        = seen | hit[i];
         fwd_data    = fwd_data | ({64{youngest[i]}} & data_q[i*64 +: 64]);
      end
   end

   assign stb_lsu_ld_hit_ls2  = |hit;
   assign stb_lsu_ld_fwd_ls2  = |(youngest & cover);
   assign stb_lsu_ld_data_ls2 = fwd_data;

   //
   // Write fault, sticky until software clears it. The first fault keeps its
   // address; a fault while the error is already set only sets the overflow
   // bit. A fault in the clear cycle starts a new error.
   //

   wire err_q;
   wire err_ovf_q;
   wire err_set = pop & biu_stb_wr_fault & ~so_q[0];
   wire err_hold = err_q & ~lsu_stb_err_clr;

   dffrl_ns #(1) err_reg (
      .din   (err_set | err_hold),
      .clk   (clk),
      .rst_l (resetn),
      .q     (err_q));

   dffrl_ns #(1) err_ovf_reg (
      .din   ((err_set & err_hold) | (err_ovf_q & ~lsu_stb_err_clr)),
      .clk   (clk),
      .rst_l (resetn),
      .q     (err_ovf_q));

   dffe_ns #(32) err_vaddr_reg (
      .din   (vaddr_q[31:0]),
      .en    (err_set & ~err_hold),
      .clk   (clk),
      .q     (stb_lsu_err_vaddr));

   assign stb_lsu_so_done  = pop & so_q[0];
   assign stb_lsu_so_fault = pop & so_q[0] & biu_stb_wr_fault;

   assign stb_lsu_err     = err_q;
   assign stb_lsu_err_ovf = err_ovf_q;

endmodule
