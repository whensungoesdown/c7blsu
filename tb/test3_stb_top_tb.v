`timescale 1ns/1ps
`include "c7blsu_defs.v"

//
// test3_stb: random loads, stores and barriers through the LSU and the STB
//
// The LSU runs in PG mode with DMW0 mapping the test region directly, so
// the MAT of every access is DMW0.MAT (parameter MAT). The BIU model
// accepts writes with a random delay, keeps several of them outstanding,
// and updates its memory only when it sends the B response. A read that
// overtakes a pending write to the same bytes therefore returns old data,
// which is the hazard the STB has to prevent.
//
// Checked:
//   - every load returns the value of a reference memory updated in
//     program order
//   - strongly-ordered (SUC, or STB_BUFFER = 0): a load is not acked by the
//     BIU while a write is outstanding, a store finishes only after its B
//   - IBAR/DBAR finish only when every store has its B response
//   - at the end the BIU memory equals the reference memory
//
// Parameters (override with vsim -G): STB_BUFFER, MAT, SEED, NOPS
//
module top_tb();

parameter STB_BUFFER = 1;
parameter MAT        = 1;       // DMW0.MAT: 0 SUC, 1 CC
parameter SEED       = 1;
parameter NOPS       = 3000;

localparam BASE   = 32'h0000_1000;
localparam NBYTES = 32;         // small region: many STB hits

reg clk;
reg resetn;

always #5 clk = ~clk;

// ECL side
reg         ecl_lsu_valid_e;
reg         ecl_lsu_ibar_e;
reg         ecl_lsu_dbar_e;
reg  [6:0]  ecl_lsu_op_e;
reg  [31:0] ecl_lsu_base_e;
reg  [31:0] ecl_lsu_offset_e;
reg  [31:0] ecl_lsu_wdata_e;

wire        lsu_ecl_data_valid_ls3;
wire [31:0] lsu_ecl_data_ls3;
wire        lsu_ecl_wr_fin_ls3;
wire        lsu_ecl_except_ale_e;
wire [31:0] lsu_ecl_except_ale_badv_e;
wire        lsu_ecl_except_buserr_ls3;
wire        lsu_ecl_except_ecc_ls3;
wire [31:0] lsu_ecl_except_buserr_badv_ls3;
wire        lsu_ecl_except_tlbr_ls2;
wire [31:0] lsu_ecl_except_tlbr_badv_ls2;
wire        lsu_except_pil_ls2;
wire [31:0] lsu_except_pil_badv_ls2;
wire        lsu_except_pis_ls2;
wire [31:0] lsu_except_pis_badv_ls2;
wire        lsu_except_ppi_ls2;
wire [31:0] lsu_except_ppi_badv_ls2;
wire        lsu_except_pme_ls2;
wire [31:0] lsu_except_pme_badv_ls2;
wire        lsu_ecl_ibar_fin_e;
wire        lsu_ecl_dbar_fin_e;
wire        lsu_ecl_sc_fin_e;
wire        lsu_sc;
wire        lsu_stb_err;
wire        lsu_stb_err_ovf;
wire [31:0] lsu_stb_err_vaddr;
wire        lsu_csr_llb_set_e;
wire        lsu_csr_llb_clr_e;

// BIU side
wire        lsu_biu_rd_req_ls2;
wire [31:0] lsu_biu_rd_addr_ls2;
reg         biu_lsu_rd_ack_ls2;
reg         biu_lsu_data_valid_ls3;
reg  [63:0] biu_lsu_data_ls3;

wire        lsu_biu_wr_req_ls2;
wire [31:0] lsu_biu_wr_addr_ls2;
wire [63:0] lsu_biu_wr_data_ls2;
wire [7:0]  lsu_biu_wr_strb_ls2;
reg         biu_lsu_wr_ack_ls2;
reg         biu_lsu_wr_fin_ls3;

c7blsu #(
   .STB_DEPTH                       (4),
   .STB_BUFFER                      (STB_BUFFER)
) dut (
   .clk                             (clk),
   .resetn                          (resetn),

   .ecl_lsu_valid_e                 (ecl_lsu_valid_e),
   .ecl_lsu_ibar_e                  (ecl_lsu_ibar_e),
   .ecl_lsu_dbar_e                  (ecl_lsu_dbar_e),
   .ecl_lsu_op_e                    (ecl_lsu_op_e),
   .ecl_lsu_base_e                  (ecl_lsu_base_e),
   .ecl_lsu_offset_e                (ecl_lsu_offset_e),
   .ecl_lsu_wdata_e                 (ecl_lsu_wdata_e),

   .lsu_ecl_data_valid_ls3          (lsu_ecl_data_valid_ls3),
   .lsu_ecl_data_ls3                (lsu_ecl_data_ls3),
   .lsu_ecl_wr_fin_ls3              (lsu_ecl_wr_fin_ls3),
   .lsu_ecl_except_ale_e          (lsu_ecl_except_ale_e),
   .lsu_ecl_except_ale_badv_e     (lsu_ecl_except_ale_badv_e),
   .lsu_ecl_except_buserr_ls3       (lsu_ecl_except_buserr_ls3),
   .lsu_ecl_except_ecc_ls3          (lsu_ecl_except_ecc_ls3),
   .lsu_ecl_except_buserr_badv_ls3  (lsu_ecl_except_buserr_badv_ls3),
   .lsu_ecl_except_tlbr_ls2         (lsu_ecl_except_tlbr_ls2),
   .lsu_ecl_except_tlbr_badv_ls2    (lsu_ecl_except_tlbr_badv_ls2),
   .lsu_except_pil_ls2              (lsu_except_pil_ls2),
   .lsu_except_pil_badv_ls2         (lsu_except_pil_badv_ls2),
   .lsu_except_pis_ls2              (lsu_except_pis_ls2),
   .lsu_except_pis_badv_ls2         (lsu_except_pis_badv_ls2),
   .lsu_except_ppi_ls2              (lsu_except_ppi_ls2),
   .lsu_except_ppi_badv_ls2         (lsu_except_ppi_badv_ls2),
   .lsu_except_pme_ls2              (lsu_except_pme_ls2),
   .lsu_except_pme_badv_ls2         (lsu_except_pme_badv_ls2),

   .lsu_ecl_ibar_fin_e                (lsu_ecl_ibar_fin_e),
   .lsu_ecl_dbar_fin_e                (lsu_ecl_dbar_fin_e),
   .lsu_ecl_sc_fin_e              (lsu_ecl_sc_fin_e),

   .lsu_sc                          (lsu_sc),
   .lsu_stb_err                     (lsu_stb_err),
   .lsu_stb_err_ovf                 (lsu_stb_err_ovf),
   .lsu_stb_err_vaddr               (lsu_stb_err_vaddr),
   .csr_lsu_stb_err_clr             (1'b0),
   .lsu_csr_llb_set_e                 (lsu_csr_llb_set_e),
   .lsu_csr_llb_clr_e                 (lsu_csr_llb_clr_e),
   .csr_lsu_llb                     (1'b0),

   .lsu_biu_rd_req_ls2              (lsu_biu_rd_req_ls2),
   .lsu_biu_rd_addr_ls2             (lsu_biu_rd_addr_ls2),
   .biu_lsu_rd_ack_ls2              (biu_lsu_rd_ack_ls2),
   .biu_lsu_data_valid_ls3          (biu_lsu_data_valid_ls3),
   .biu_lsu_data_ls3                (biu_lsu_data_ls3),
   .biu_lsu_fault_ls3               (1'b0),
   .biu_lsu_fault_code_ls3          (2'b00),

   .lsu_biu_wr_req_ls2              (lsu_biu_wr_req_ls2),
   .lsu_biu_wr_addr_ls2             (lsu_biu_wr_addr_ls2),
   .lsu_biu_wr_data_ls2             (lsu_biu_wr_data_ls2),
   .lsu_biu_wr_strb_ls2             (lsu_biu_wr_strb_ls2),
   .biu_lsu_wr_ack_ls2              (biu_lsu_wr_ack_ls2),
   .biu_lsu_wr_fin_ls3              (biu_lsu_wr_fin_ls3),
   .biu_lsu_wr_fault_ls3            (1'b0),
   .biu_lsu_wr_fault_code_ls3       (2'b00),

   // PG mode, DMW0 maps 0x0000_0000-0x1fff_ffff to itself with MAT
   .csr_lsu_crmd_da                 (1'b0),
   .csr_lsu_crmd_pg                 (1'b1),
   .csr_lsu_dmw0_pseg               (3'b000),
   .csr_lsu_dmw0_vseg               (3'b000),
   .csr_lsu_dmw1_pseg               (3'b111),
   .csr_lsu_dmw1_vseg               (3'b111),
   .csr_lsu_dmw0_mat                (MAT[1:0]),
   .csr_lsu_dmw1_mat                (2'b00),

   .csr_dtlb_tlbehi_vppn            (19'b0),
   .csr_dtlb_tlbidx_ne              (1'b1),
   .csr_dtlb_tlbidx_ps              (6'd12),
   .csr_dtlb_tlbidx_i_d             (1'b0),
   .csr_dtlb_tlbidx_index           (5'b0),
   .csr_dtlb_tlbelo0_ppn            (20'b0),
   .csr_dtlb_tlbelo0_g              (1'b0),
   .csr_dtlb_tlbelo0_mat            (2'b0),
   .csr_dtlb_tlbelo0_plv            (2'b0),
   .csr_dtlb_tlbelo0_d              (1'b0),
   .csr_dtlb_tlbelo0_v              (1'b0),
   .csr_dtlb_tlbelo1_ppn            (20'b0),
   .csr_dtlb_tlbelo1_g              (1'b0),
   .csr_dtlb_tlbelo1_mat            (2'b0),
   .csr_dtlb_tlbelo1_plv            (2'b0),
   .csr_dtlb_tlbelo1_d              (1'b0),
   .csr_dtlb_tlbelo1_v              (1'b0),
   .csr_dtlb_asid_asid              (10'b0),
   .csr_dtlb_tlbrefill_ctx          (1'b0),
   .csr_dtlb_crmd_plv               (2'b0),
   .exu_dtlb_random_index           (5'b0),
   .csr_dtlb_tlbfill_vld_e          (1'b0),
   .csr_dtlb_tlbwr_vld_e            (1'b0),
   .exu_dtlb_tlbsrch_vld_e          (1'b0),
   .exu_dtlb_tlbsrch_vld_m          (1'b0),
   .exu_dtlb_invtlb_vld_e           (1'b0),
   .exu_dtlb_invtlb_op_e            (5'b0),
   .exu_dtlb_invtlb_asid_e          (10'b0),
   .exu_dtlb_invtlb_vppn_e          (19'b0),

   .dtlb_csr_tlbidx_index           (),
   .dtlb_csr_tlbehi_vppn            (),
   .dtlb_csr_tlbelo_g               (),
   .dtlb_csr_tlbidx_ps              (),
   .dtlb_csr_tlbidx_e               (),
   .dtlb_csr_tlbelo0_v              (),
   .dtlb_csr_tlbelo0_d              (),
   .dtlb_csr_tlbelo0_mat            (),
   .dtlb_csr_tlbelo0_plv            (),
   .dtlb_csr_tlbelo0_ppn            (),
   .dtlb_csr_tlbelo1_v              (),
   .dtlb_csr_tlbelo1_d              (),
   .dtlb_csr_tlbelo1_mat            (),
   .dtlb_csr_tlbelo1_plv            (),
   .dtlb_csr_tlbelo1_ppn            (),
   .dtlb_csr_asid_asid              ()
);

wire strongly_ordered = (STB_BUFFER == 0) || (MAT == 0);

integer seed;
integer errors;

//
// Memories: the BIU memory (updated at B) and the reference (program order)
//

reg [7:0] mem     [0:NBYTES-1];
reg [7:0] ref_mem [0:NBYTES-1];

function integer off;          // byte index in the region
   input [31:0] a;
   off = a - BASE;
endfunction

//
// BIU model
//

// read: ack with a random delay, data 1..8 cycles later, read at return
reg         rd_busy;
reg [31:0]  rd_addr;
integer     rd_wait;

// writes: up to 8 outstanding, B in order after 2..15 cycles
reg [31:0]  wq_addr [0:7];
reg [63:0]  wq_data [0:7];
reg [7:0]   wq_strb [0:7];
integer     wq_wait [0:7];
integer     wq_n;

integer     stores_issued;      // stores sent by the ECL model
integer     stores_done;        // B responses
integer     loads_fwd, ld_wait_cycles, st_full_cycles;

integer     k, b;

always @(negedge clk) begin
   if (!resetn) begin
      biu_lsu_rd_ack_ls2     <= 1'b0;
      biu_lsu_data_valid_ls3 <= 1'b0;
      biu_lsu_wr_ack_ls2     <= 1'b0;
      biu_lsu_wr_fin_ls3     <= 1'b0;
      rd_busy = 0;
      wq_n    = 0;
   end else begin
      // read data
      biu_lsu_data_valid_ls3 <= 1'b0;
      if (rd_busy) begin
         if (rd_wait == 0) begin
            for (b = 0; b < 8; b = b + 1)
               biu_lsu_data_ls3[b*8 +: 8] <= mem[off({rd_addr[31:3], 3'b000}) + b];
            biu_lsu_data_valid_ls3 <= 1'b1;
            rd_busy = 0;
         end else
            rd_wait = rd_wait - 1;
      end

      // read ack: only while the request is up, as in c7bbiu_rd_arb
      if (lsu_biu_rd_req_ls2 && !rd_busy && ($random(seed) & 3) == 0) begin
         biu_lsu_rd_ack_ls2 <= 1'b1;
         rd_busy = 1;
         rd_addr = lsu_biu_rd_addr_ls2;
         rd_wait = ($random(seed) & 7);
         if (strongly_ordered && (wq_n != 0)) begin
            $display("[%0t] ERROR: strongly-ordered load acked with %0d write(s) outstanding", $time, wq_n);
            errors = errors + 1;
         end
      end else
         biu_lsu_rd_ack_ls2 <= 1'b0;

      // B response for the oldest write
      biu_lsu_wr_fin_ls3 <= 1'b0;
      if (wq_n != 0) begin
         if (wq_wait[0] == 0) begin
            for (b = 0; b < 8; b = b + 1)
               if (wq_strb[0][b])
                  mem[off({wq_addr[0][31:3], 3'b000}) + b] = wq_data[0][b*8 +: 8];
            biu_lsu_wr_fin_ls3 <= 1'b1;
            stores_done = stores_done + 1;
            for (k = 0; k < 7; k = k + 1) begin
               wq_addr[k] = wq_addr[k+1];
               wq_data[k] = wq_data[k+1];
               wq_strb[k] = wq_strb[k+1];
               wq_wait[k] = wq_wait[k+1];
            end
            wq_n = wq_n - 1;
         end
         for (k = 0; k < wq_n; k = k + 1)
            if (wq_wait[k] > 0) wq_wait[k] = wq_wait[k] - 1;
      end

      // write ack: only while the request is up, as in c7bbiu_wr_arb
      if (lsu_biu_wr_req_ls2 && wq_n < 8 && ($random(seed) & 1) == 0) begin
         biu_lsu_wr_ack_ls2 <= 1'b1;
         wq_addr[wq_n] = lsu_biu_wr_addr_ls2;
         wq_data[wq_n] = lsu_biu_wr_data_ls2;
         wq_strb[wq_n] = lsu_biu_wr_strb_ls2;
         wq_wait[wq_n] = 2 + ({$random(seed)} % 14);
         wq_n = wq_n + 1;
      end else
         biu_lsu_wr_ack_ls2 <= 1'b0;
   end
end

// coverage counters
always @(posedge clk) begin
   if (resetn) begin
      if (dut.ld_fwd_ls2)               loads_fwd      = loads_fwd + 1;
      if (dut.ld_wait_q)                ld_wait_cycles = ld_wait_cycles + 1;
      if (dut.st_wait_q)                st_full_cycles = st_full_cycles + 1;
   end
end

// any exception is an error in this test
always @(negedge clk) begin
   if (resetn && (lsu_ecl_except_ale_e | lsu_ecl_except_buserr_ls3 | lsu_ecl_except_tlbr_ls2 | lsu_stb_err |
                  lsu_except_pil_ls2 | lsu_except_pis_ls2 | lsu_except_ppi_ls2 | lsu_except_pme_ls2)) begin
      $display("[%0t] ERROR: unexpected exception", $time);
      errors = errors + 1;
   end
end

//
// ECL model: one operation at a time, the next one starts the cycle after
// it ends (lsu_end), as in c7bexu_ecl
//

localparam K_LOAD = 0, K_STORE = 1, K_DBAR = 2, K_IBAR = 3;

task run_op;
   input integer   kind;
   input [6:0]     op;
   input [31:0]    addr;
   input [31:0]    wdata;
   input [31:0]    expect;
   reg             done;
   integer         cyc;
   begin
      @(negedge clk);
      ecl_lsu_valid_e  = 1'b1;
      ecl_lsu_op_e     = op;
      ecl_lsu_ibar_e   = (kind == K_IBAR);
      ecl_lsu_dbar_e   = (kind == K_DBAR);
      ecl_lsu_base_e   = BASE;
      ecl_lsu_offset_e = addr - BASE;
      ecl_lsu_wdata_e  = wdata;
      if (kind == K_STORE)
         stores_issued = stores_issued + 1;

      done = 1'b0;
      cyc  = 0;
      while (!done) begin
         #1;
         case (kind)
            K_LOAD:  done = lsu_ecl_data_valid_ls3;
            K_STORE: done = lsu_ecl_wr_fin_ls3;
            K_DBAR:  done = lsu_ecl_dbar_fin_e;
            K_IBAR:  done = lsu_ecl_ibar_fin_e;
         endcase
         if (done) begin
            if (kind == K_LOAD && lsu_ecl_data_ls3 !== expect) begin
               $display("[%0t] ERROR: load op %0d addr 0x%h: got 0x%h, expected 0x%h",
                        $time, op, addr, lsu_ecl_data_ls3, expect);
               errors = errors + 1;
            end
            if ((kind == K_DBAR || kind == K_IBAR) && stores_done != stores_issued) begin
               $display("[%0t] ERROR: barrier finished with %0d store(s) not written",
                        $time, stores_issued - stores_done);
               errors = errors + 1;
            end
            if (kind == K_STORE && strongly_ordered && stores_done != stores_issued) begin
               $display("[%0t] ERROR: strongly-ordered store finished before its B response", $time);
               errors = errors + 1;
            end
         end else begin
            @(negedge clk);
            ecl_lsu_valid_e = 1'b0;
            ecl_lsu_ibar_e  = 1'b0;
            ecl_lsu_dbar_e  = 1'b0;
            cyc = cyc + 1;
            if (cyc > 500) begin
               $display("[%0t] ERROR: op %0d addr 0x%h did not finish (hang)", $time, op, addr);
               errors = errors + 1;
               $finish;
            end
         end
      end
      // the end cycle; the next operation starts at the next negedge
      @(negedge clk);
      ecl_lsu_valid_e = 1'b0;
      ecl_lsu_ibar_e  = 1'b0;
      ecl_lsu_dbar_e  = 1'b0;
   end
endtask

// random operation, reference memory updated in program order
task random_op;
   integer    r, size, i;
   reg [31:0] a, wd, ex;
   reg [6:0]  op;
   reg [31:0] v;
   reg        uns;
   begin
      r = {$random(seed)} % 100;
      if (r < 3) begin
         run_op(K_DBAR, `LLSU_IDLE, BASE, 0, 0);
      end else if (r < 5) begin
         run_op(K_IBAR, `LLSU_IDLE, BASE, 0, 0);
      end else begin
         size = 1 << ({$random(seed)} % 3);                // 1, 2, 4 bytes
         a    = BASE + (({$random(seed)} % NBYTES) & ~(size - 1));
         if (r < 50) begin
            // store
            wd = $random(seed);
            op = (size == 1) ? `LLSU_ST_B : (size == 2) ? `LLSU_ST_H : `LLSU_ST_W;
            for (i = 0; i < size; i = i + 1)
               ref_mem[off(a) + i] = wd[i*8 +: 8];
            run_op(K_STORE, op, a, wd, 0);
         end else begin
            // load
            uns = $random(seed);
            v = 0;
            for (i = 0; i < size; i = i + 1)
               v[i*8 +: 8] = ref_mem[off(a) + i];
            if (size == 1) begin
               op = uns ? `LLSU_LD_BU : `LLSU_LD_B;
               ex = uns ? {24'b0, v[7:0]} : {{24{v[7]}}, v[7:0]};
            end else if (size == 2) begin
               op = uns ? `LLSU_LD_HU : `LLSU_LD_H;
               ex = uns ? {16'b0, v[15:0]} : {{16{v[15]}}, v[15:0]};
            end else begin
               op = `LLSU_LD_W;
               ex = v;
            end
            run_op(K_LOAD, op, a, 0, ex);
         end
      end
      // random gap, sometimes several stores back to back fill the STB
      repeat ({$random(seed)} % 3) @(negedge clk);
   end
endtask

integer n;

initial begin
   seed   = SEED;
   errors = 0;
   stores_issued = 0; stores_done = 0;
   loads_fwd = 0; ld_wait_cycles = 0; st_full_cycles = 0;

   clk = 0;
   resetn = 0;
   ecl_lsu_valid_e = 0; ecl_lsu_ibar_e = 0; ecl_lsu_dbar_e = 0;
   ecl_lsu_op_e = 0; ecl_lsu_base_e = 0; ecl_lsu_offset_e = 0; ecl_lsu_wdata_e = 0;
   biu_lsu_data_ls3 = 0;

   for (n = 0; n < NBYTES; n = n + 1) begin
      mem[n]     = $random(seed);
      ref_mem[n] = mem[n];
   end

   repeat (4) @(negedge clk);
   resetn = 1;
   repeat (2) @(negedge clk);

   $display("test3_stb: STB_BUFFER=%0d MAT=%0d SEED=%0d NOPS=%0d", STB_BUFFER, MAT, SEED, NOPS);

   for (n = 0; n < NOPS; n = n + 1)
      random_op;

   // drain and compare the whole region
   run_op(K_DBAR, `LLSU_IDLE, BASE, 0, 0);
   for (n = 0; n < NBYTES; n = n + 1)
      if (mem[n] !== ref_mem[n]) begin
         $display("ERROR: memory byte 0x%h: 0x%h, expected 0x%h", BASE + n, mem[n], ref_mem[n]);
         errors = errors + 1;
      end

   $display("stores %0d, B responses %0d, loads forwarded %0d, load wait cycles %0d, STB full cycles %0d",
            stores_issued, stores_done, loads_fwd, ld_wait_cycles, st_full_cycles);
   if (errors == 0)
      $display("PASS");
   else
      $display("FAIL: %0d error(s)", errors);
   $finish;
end

endmodule
