`timescale 1ns/1ps
`include "c7blsu_defs.v"

//
// test4_stb_err: write errors with the store buffer (STB_BUFFER = 1)
//
// The BIU model answers every write to physical 0x0000_F000-0x0000_FFFF
// with an error (biu_lsu_wr_fault_ls3) and leaves memory unchanged.
//
//   VA 0x0000_xxxx  DMW0, MAT=CC   buffered store, its error is asynchronous
//   VA 0x2000_xxxx  DMW1, MAT=SUC  strongly ordered, its error is precise
//
// Checked:
//   1. A buffered store to the error region finishes normally (no bus
//      error), loads and stores go on, and lsu_stb_err rises with the
//      store's virtual address once its B response arrives.
//   2. A second error keeps the first address and sets the overflow bit.
//   3. csr_lsu_stb_err_clr clears both.
//   4. A strongly-ordered store to the error region takes a precise bus
//      error with its own address and does not set lsu_stb_err.
//   5. A buffered error followed by a good strongly-ordered store: the
//      strongly-ordered store finishes normally (it is not blamed), the
//      error is reported through lsu_stb_err.
//   6. Memory: failed writes leave memory unchanged, good writes land.
//
module top_tb();

reg clk;
reg resetn;

always #5 clk = ~clk;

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
wire        lsu_csr_llb_set_e;
wire        lsu_csr_llb_clr_e;
wire        lsu_stb_err;
wire        lsu_stb_err_ovf;
wire [31:0] lsu_stb_err_vaddr;
reg         csr_lsu_stb_err_clr;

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
reg         biu_lsu_wr_fault_ls3;

c7blsu #(
   .STB_DEPTH                       (4),
   .STB_BUFFER                      (1)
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
   .csr_lsu_stb_err_clr             (csr_lsu_stb_err_clr),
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
   .biu_lsu_wr_fault_ls3            (biu_lsu_wr_fault_ls3),
   .biu_lsu_wr_fault_code_ls3       (2'b00),

   // PG mode: DMW0 0x0000_0000-0x1fff_ffff -> PA 0, MAT=CC (buffered)
   //          DMW1 0x2000_0000-0x3fff_ffff -> PA 0, MAT=SUC (strongly ordered)
   .csr_lsu_crmd_da                 (1'b0),
   .csr_lsu_crmd_pg                 (1'b1),
   .csr_lsu_dmw0_pseg               (3'b000),
   .csr_lsu_dmw0_vseg               (3'b000),
   .csr_lsu_dmw1_pseg               (3'b000),
   .csr_lsu_dmw1_vseg               (3'b001),
   .csr_lsu_dmw0_mat                (2'b01),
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

integer errors;

//
// Memory, 64 KB at PA 0, and the BIU model
//
// Read: ack 1 cycle after the request, data 3 cycles later.
// Write: ack 1 cycle after the request, B response 4 cycles later; one
// write at a time is enough here. PA 0xF000-0xFFFF answers with an error.
//

reg [7:0] mem [0:65535];

reg         rd_busy;
reg [31:0]  rd_addr;
integer     rd_wait;

reg         wr_busy;
reg [31:0]  wr_addr;
reg [63:0]  wr_data;
reg [7:0]   wr_strb;
integer     wr_wait;

integer     b;

wire wr_err_region = (wr_addr[31:12] == 20'h0000F);

always @(negedge clk) begin
   if (!resetn) begin
      biu_lsu_rd_ack_ls2     <= 1'b0;
      biu_lsu_data_valid_ls3 <= 1'b0;
      biu_lsu_wr_ack_ls2     <= 1'b0;
      biu_lsu_wr_fin_ls3     <= 1'b0;
      biu_lsu_wr_fault_ls3   <= 1'b0;
      rd_busy = 0;
      wr_busy = 0;
   end else begin
      biu_lsu_data_valid_ls3 <= 1'b0;
      if (rd_busy) begin
         if (rd_wait == 0) begin
            for (b = 0; b < 8; b = b + 1)
               biu_lsu_data_ls3[b*8 +: 8] <= mem[{rd_addr[15:3], 3'b000} + b];
            biu_lsu_data_valid_ls3 <= 1'b1;
            rd_busy = 0;
         end else
            rd_wait = rd_wait - 1;
      end
      if (lsu_biu_rd_req_ls2 && !rd_busy && !biu_lsu_rd_ack_ls2) begin
         biu_lsu_rd_ack_ls2 <= 1'b1;
         rd_busy = 1;
         rd_addr = lsu_biu_rd_addr_ls2;
         rd_wait = 2;
      end else
         biu_lsu_rd_ack_ls2 <= 1'b0;

      biu_lsu_wr_fin_ls3   <= 1'b0;
      biu_lsu_wr_fault_ls3 <= 1'b0;
      if (wr_busy) begin
         if (wr_wait == 0) begin
            if (wr_err_region)
               biu_lsu_wr_fault_ls3 <= 1'b1;
            else begin
               for (b = 0; b < 8; b = b + 1)
                  if (wr_strb[b])
                     mem[{wr_addr[15:3], 3'b000} + b] = wr_data[b*8 +: 8];
               biu_lsu_wr_fin_ls3 <= 1'b1;
            end
            wr_busy = 0;
         end else
            wr_wait = wr_wait - 1;
      end
      if (lsu_biu_wr_req_ls2 && !wr_busy && !biu_lsu_wr_ack_ls2) begin
         biu_lsu_wr_ack_ls2 <= 1'b1;
         wr_busy = 1;
         wr_addr = lsu_biu_wr_addr_ls2;
         wr_data = lsu_biu_wr_data_ls2;
         wr_strb = lsu_biu_wr_strb_ls2;
         wr_wait = 3;
      end else
         biu_lsu_wr_ack_ls2 <= 1'b0;
   end
end

// exceptions other than the expected bus errors are errors
always @(negedge clk)
   if (resetn && (lsu_ecl_except_ale_e | lsu_ecl_except_tlbr_ls2 |
                  lsu_except_pil_ls2 | lsu_except_pis_ls2 | lsu_except_ppi_ls2 | lsu_except_pme_ls2)) begin
      $display("[%0t] ERROR: unexpected exception", $time);
      errors = errors + 1;
   end

//
// ECL model: one operation at a time. result: 0 done, 1 bus error.
//

localparam K_LOAD = 0, K_STORE = 1, K_DBAR = 2;

reg [31:0] ld_data;
reg [31:0] be_badv;

task run_op;
   input  integer   kind;
   input  [6:0]     op;
   input  [31:0]    addr;
   input  [31:0]    wdata;
   output integer   result;
   reg              done;
   integer          cyc;
   begin
      @(negedge clk);
      ecl_lsu_valid_e  = 1'b1;
      ecl_lsu_op_e     = op;
      ecl_lsu_dbar_e   = (kind == K_DBAR);
      ecl_lsu_base_e   = addr;
      ecl_lsu_offset_e = 32'b0;
      ecl_lsu_wdata_e  = wdata;
      done   = 1'b0;
      result = 0;
      cyc    = 0;
      while (!done) begin
         #1;
         if (lsu_ecl_except_buserr_ls3) begin
            done    = 1'b1;
            result  = 1;
            be_badv = lsu_ecl_except_buserr_badv_ls3;
         end else case (kind)
            K_LOAD:  begin done = lsu_ecl_data_valid_ls3; ld_data = lsu_ecl_data_ls3; end
            K_STORE: done = lsu_ecl_wr_fin_ls3;
            K_DBAR:  done = lsu_ecl_dbar_fin_e;
         endcase
         if (!done) begin
            @(negedge clk);
            ecl_lsu_valid_e = 1'b0;
            ecl_lsu_dbar_e  = 1'b0;
            cyc = cyc + 1;
            if (cyc > 200) begin
               $display("[%0t] ERROR: op %0d addr 0x%h did not finish", $time, op, addr);
               errors = errors + 1;
               $finish;
            end
         end
      end
      @(negedge clk);
      ecl_lsu_valid_e = 1'b0;
      ecl_lsu_dbar_e  = 1'b0;
   end
endtask

task check;
   input        cond;
   input [8*72-1:0] msg;
   begin
      if (!cond) begin
         $display("[%0t] ERROR: %0s", $time, msg);
         errors = errors + 1;
      end
   end
endtask

task store;
   input [31:0] addr;
   input [31:0] data;
   output integer r;
   begin
      run_op(K_STORE, `LLSU_ST_W, addr, data, r);
   end
endtask

task load;
   input [31:0] addr;
   output integer r;
   begin
      run_op(K_LOAD, `LLSU_LD_W, addr, 0, r);
   end
endtask

task dbar;
   integer r;
   begin
      run_op(K_DBAR, `LLSU_IDLE, 0, 0, r);
   end
endtask

task clear_err;
   begin
      @(negedge clk);
      csr_lsu_stb_err_clr = 1'b1;
      @(negedge clk);
      csr_lsu_stb_err_clr = 1'b0;
   end
endtask

integer r, n;

initial begin
   errors = 0;
   clk = 0;
   resetn = 0;
   ecl_lsu_valid_e = 0; ecl_lsu_ibar_e = 0; ecl_lsu_dbar_e = 0;
   ecl_lsu_op_e = 0; ecl_lsu_base_e = 0; ecl_lsu_offset_e = 0; ecl_lsu_wdata_e = 0;
   csr_lsu_stb_err_clr = 0;
   biu_lsu_data_ls3 = 0;
   for (n = 0; n < 65536; n = n + 1)
      mem[n] = 8'h00;

   repeat (4) @(negedge clk);
   resetn = 1;
   repeat (2) @(negedge clk);

   // 1. buffered store to the error region: finishes, error comes later
   $display("1. buffered store, write error");
   store(32'h0000_F000, 32'h1111_1111, r);
   check(r == 0, "buffered store took a bus error");
   store(32'h0000_1000, 32'hA5A5_0001, r);
   check(r == 0, "store after a pending error failed");
   load(32'h0000_1000, r);
   check(r == 0 && ld_data == 32'hA5A5_0001, "load after a pending error wrong");
   dbar;
   check(lsu_stb_err === 1'b1, "lsu_stb_err not set after the B error");
   check(lsu_stb_err_vaddr === 32'h0000_F000, "lsu_stb_err_vaddr wrong");
   check(lsu_stb_err_ovf === 1'b0, "overflow set after one error");

   // 2. second error: first address kept, overflow set
   $display("2. second error");
   store(32'h0000_F004, 32'h2222_2222, r);
   check(r == 0, "second buffered store took a bus error");
   dbar;
   check(lsu_stb_err === 1'b1 && lsu_stb_err_vaddr === 32'h0000_F000, "first address not kept");
   check(lsu_stb_err_ovf === 1'b1, "overflow not set by the second error");

   // 3. clear
   $display("3. clear");
   clear_err;
   check(lsu_stb_err === 1'b0 && lsu_stb_err_ovf === 1'b0, "clear did not clear");

   // 4. strongly-ordered store to the error region: precise bus error
   $display("4. strongly-ordered store, write error");
   store(32'h2000_F00C, 32'h3333_3333, r);
   check(r == 1, "strongly-ordered store did not take a bus error");
   check(be_badv === 32'h2000_F00C, "bus error BADV is not the store's address");
   repeat (3) @(negedge clk);
   check(lsu_stb_err === 1'b0, "strongly-ordered error also set lsu_stb_err");

   // 5. buffered error, then a good strongly-ordered store
   $display("5. buffered error, then a good strongly-ordered store");
   store(32'h0000_F010, 32'h4444_4444, r);
   check(r == 0, "buffered store took a bus error");
   store(32'h2000_1004, 32'hA5A5_0002, r);
   check(r == 0, "good strongly-ordered store blamed for an older error");
   check(lsu_stb_err === 1'b1 && lsu_stb_err_vaddr === 32'h0000_F010, "buffered error not reported");
   clear_err;

   // 6. memory
   $display("6. memory");
   check({mem[16'hF003], mem[16'hF002], mem[16'hF001], mem[16'hF000]} == 32'h0, "failed write changed memory");
   check({mem[16'hF00F], mem[16'hF00E], mem[16'hF00D], mem[16'hF00C]} == 32'h0, "failed write changed memory");
   check({mem[16'h1003], mem[16'h1002], mem[16'h1001], mem[16'h1000]} == 32'hA5A5_0001, "good buffered write missing");
   check({mem[16'h1007], mem[16'h1006], mem[16'h1005], mem[16'h1004]} == 32'hA5A5_0002, "good strongly-ordered write missing");
   load(32'h0000_1004, r);
   check(r == 0 && ld_data == 32'hA5A5_0002, "load of the strongly-ordered write wrong");

   repeat (5) @(negedge clk);
   if (errors == 0)
      $display("PASS");
   else
      $display("FAIL: %0d error(s)", errors);
   $finish;
end

endmodule
