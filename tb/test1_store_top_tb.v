`timescale 1ns/1ps

module top_tb();

// Global signals
reg clk;
reg resetn;

// ECL interface signals
reg ecl_lsu_valid_e;
reg ecl_lsu_ibar_e;          // ibar input
reg ecl_lsu_dbar_e;          // dbar input
reg [6:0] ecl_lsu_op_e;
reg [31:0] ecl_lsu_base_e;
reg [31:0] ecl_lsu_offset_e;
reg [31:0] ecl_lsu_wdata_e;

// LSU output signals
wire lsu_ecl_data_valid_ls3;
wire [31:0] lsu_ecl_data_ls3;
wire lsu_ecl_wr_fin_ls3;
wire lsu_ecl_except_ale_e;
wire [31:0] lsu_ecl_except_badv_ls1;
wire lsu_ecl_except_buserr_ls3;
wire lsu_ecl_except_ecc_ls3;
wire [31:0] lsu_ecl_except_buserr_badv_ls3;

// Exception outputs
wire lsu_ecl_except_tlbr_ls2;
wire [31:0] lsu_ecl_except_tlbr_badv_ls2;

// New detailed exception outputs (added)
wire lsu_except_pil_ls2;
wire [31:0] lsu_except_pil_badv_ls2;
wire lsu_except_pis_ls2;
wire [31:0] lsu_except_pis_badv_ls2;
wire lsu_except_ppi_ls2;
wire [31:0] lsu_except_ppi_badv_ls2;
wire lsu_except_pme_ls2;
wire [31:0] lsu_except_pme_badv_ls2;

// New output signals for ibar/dbar/sc and LL/SC
wire lsu_ecl_ibar_fin_e;
wire lsu_ecl_dbar_fin_e;
wire lsu_ecl_sc_fin_e;        // SC finish at LS1
wire lsu_csr_llb_set_e;           // Set LLbit from LSU (for ll.w)
wire lsu_csr_llb_clr_e;           // Clear LLbit from LSU (for sc.w success)

// BIU interface
wire lsu_biu_rd_req_ls2;
wire [31:0] lsu_biu_rd_addr_ls2;
reg biu_lsu_rd_ack_ls2;
reg biu_lsu_data_valid_ls3;
reg [63:0] biu_lsu_data_ls3;
reg biu_lsu_fault_ls3;
reg [1:0] biu_lsu_fault_code_ls3;

wire lsu_biu_wr_req_ls2;
wire [31:0] lsu_biu_wr_addr_ls2;
wire [63:0] lsu_biu_wr_data_ls2;
wire [7:0] lsu_biu_wr_strb_ls2;

reg biu_lsu_wr_ack_ls2;
reg biu_lsu_wr_fin_ls3;
reg biu_lsu_wr_fault_ls3;
reg [1:0] biu_lsu_wr_fault_code_ls3;

// Input from CSR (driven by test)
reg csr_lsu_llb;               // Current LLbit value from CSR

// CSR/DMW inputs (fixed values for test)
wire lsu_sc = 1'b0;                    // SC indicator (fixed to 0 for store tests)
wire csr_lsu_crmd_da = 1'b1;           // Direct address mode enabled (DA=1)
wire csr_lsu_crmd_pg = 1'b0;           // Paging disabled (PG=0)
wire [2:0] csr_lsu_dmw0_pseg = 3'b0;
wire [2:0] csr_lsu_dmw0_vseg = 3'b0;
wire [2:0] csr_lsu_dmw1_pseg = 3'b0;
wire [2:0] csr_lsu_dmw1_vseg = 3'b0;

// TLB output ports from DUT (must be connected)
wire [18:0] csr_dtlb_tlbehi_vppn;
wire        csr_dtlb_tlbidx_ne;
wire [5:0]  csr_dtlb_tlbidx_ps;
wire [4:0]  csr_dtlb_tlbidx_index;
wire [19:0] csr_dtlb_tlbelo0_ppn;
wire        csr_dtlb_tlbelo0_g;
wire [1:0]  csr_dtlb_tlbelo0_mat;
wire [1:0]  csr_dtlb_tlbelo0_plv;
wire        csr_dtlb_tlbelo0_d;
wire        csr_dtlb_tlbelo0_v;
wire [19:0] csr_dtlb_tlbelo1_ppn;
wire        csr_dtlb_tlbelo1_g;
wire [1:0]  csr_dtlb_tlbelo1_mat;
wire [1:0]  csr_dtlb_tlbelo1_plv;
wire        csr_dtlb_tlbelo1_d;
wire        csr_dtlb_tlbelo1_v;
wire        csr_dtlb_tlbrefill_ctx;
wire [4:0]  exu_dtlb_random_index;
wire        csr_dtlb_tlbfill_vld_e;

// New TLB inputs (driven from test)
reg csr_dtlb_tlbidx_i_d;
reg [9:0] csr_dtlb_asid_asid;
reg csr_dtlb_tlbwr_vld_e;
reg exu_dtlb_tlbsrch_vld_e;
reg exu_dtlb_tlbsrch_vld_m;
reg exu_dtlb_invtlb_vld_e;
reg [4:0] exu_dtlb_invtlb_op_e;
reg [9:0] exu_dtlb_invtlb_asid_e;
reg [18:0] exu_dtlb_invtlb_vppn_e;

// New input from CSR (for PPI detection)
reg [1:0] csr_dtlb_crmd_plv;

// DTLB readback outputs (from DUT, unused)
wire [4:0]  dtlb_csr_tlbidx_index;
wire [18:0] dtlb_csr_tlbehi_vppn;
wire        dtlb_csr_tlbelo_g;
wire [5:0]  dtlb_csr_tlbidx_ps;
wire        dtlb_csr_tlbidx_e;
wire        dtlb_csr_tlbelo0_v;
wire        dtlb_csr_tlbelo0_d;
wire [1:0]  dtlb_csr_tlbelo0_mat;
wire [1:0]  dtlb_csr_tlbelo0_plv;
wire [19:0] dtlb_csr_tlbelo0_ppn;
wire        dtlb_csr_tlbelo1_v;
wire        dtlb_csr_tlbelo1_d;
wire [1:0]  dtlb_csr_tlbelo1_mat;
wire [1:0]  dtlb_csr_tlbelo1_plv;
wire [19:0] dtlb_csr_tlbelo1_ppn;
wire [9:0]  dtlb_csr_asid_asid;

// DUT instantiation
c7blsu uut (
    .clk(clk),
    .resetn(resetn),
    
    // ECL interface
    .ecl_lsu_valid_e(ecl_lsu_valid_e),
    .ecl_lsu_ibar_e(ecl_lsu_ibar_e),
    .ecl_lsu_dbar_e(ecl_lsu_dbar_e),
    .ecl_lsu_op_e(ecl_lsu_op_e),
    .ecl_lsu_base_e(ecl_lsu_base_e),
    .ecl_lsu_offset_e(ecl_lsu_offset_e),
    .ecl_lsu_wdata_e(ecl_lsu_wdata_e),
    
    .lsu_ecl_data_valid_ls3(lsu_ecl_data_valid_ls3),
    .lsu_ecl_data_ls3(lsu_ecl_data_ls3),
    .lsu_ecl_wr_fin_ls3(lsu_ecl_wr_fin_ls3),
    .lsu_ecl_except_ale_e(lsu_ecl_except_ale_e),
    .lsu_ecl_except_ale_badv_e(lsu_ecl_except_badv_ls1),
    .lsu_ecl_except_buserr_ls3(lsu_ecl_except_buserr_ls3),
    .lsu_ecl_except_ecc_ls3(lsu_ecl_except_ecc_ls3),
    .lsu_ecl_except_buserr_badv_ls3(lsu_ecl_except_buserr_badv_ls3),
    
    // New exception outputs
    .lsu_ecl_except_tlbr_ls2(lsu_ecl_except_tlbr_ls2),
    .lsu_ecl_except_tlbr_badv_ls2(lsu_ecl_except_tlbr_badv_ls2),
    .lsu_except_pil_ls2(lsu_except_pil_ls2),
    .lsu_except_pil_badv_ls2(lsu_except_pil_badv_ls2),
    .lsu_except_pis_ls2(lsu_except_pis_ls2),
    .lsu_except_pis_badv_ls2(lsu_except_pis_badv_ls2),
    .lsu_except_ppi_ls2(lsu_except_ppi_ls2),
    .lsu_except_ppi_badv_ls2(lsu_except_ppi_badv_ls2),
    .lsu_except_pme_ls2(lsu_except_pme_ls2),
    .lsu_except_pme_badv_ls2(lsu_except_pme_badv_ls2),
    
    .lsu_ecl_ibar_fin_e(lsu_ecl_ibar_fin_e),
    .lsu_ecl_dbar_fin_e(lsu_ecl_dbar_fin_e),
    .lsu_ecl_sc_fin_e(lsu_ecl_sc_fin_e),
    .lsu_csr_llb_set_e(lsu_csr_llb_set_e),
    .lsu_csr_llb_clr_e(lsu_csr_llb_clr_e),
    .csr_lsu_llb(csr_lsu_llb),
    
    // CSR/DMW inputs (fixed)
    .lsu_sc(lsu_sc),
    .lsu_stb_err(),
    .lsu_stb_err_ovf(),
    .lsu_stb_err_vaddr(),
    .csr_lsu_stb_err_clr(1'b0),
    .csr_lsu_crmd_da(csr_lsu_crmd_da),
    .csr_lsu_crmd_pg(csr_lsu_crmd_pg),
    .csr_lsu_dmw0_mat(2'b00),
    .csr_lsu_dmw1_mat(2'b00),
    .csr_lsu_dmw0_pseg(csr_lsu_dmw0_pseg),
    .csr_lsu_dmw0_vseg(csr_lsu_dmw0_vseg),
    .csr_lsu_dmw1_pseg(csr_lsu_dmw1_pseg),
    .csr_lsu_dmw1_vseg(csr_lsu_dmw1_vseg),
    
    // TLB outputs (existing)
    .csr_dtlb_tlbehi_vppn(csr_dtlb_tlbehi_vppn),
    .csr_dtlb_tlbidx_ne(csr_dtlb_tlbidx_ne),
    .csr_dtlb_tlbidx_ps(csr_dtlb_tlbidx_ps),
    .csr_dtlb_tlbidx_index(csr_dtlb_tlbidx_index),
    .csr_dtlb_tlbelo0_ppn(csr_dtlb_tlbelo0_ppn),
    .csr_dtlb_tlbelo0_g(csr_dtlb_tlbelo0_g),
    .csr_dtlb_tlbelo0_mat(csr_dtlb_tlbelo0_mat),
    .csr_dtlb_tlbelo0_plv(csr_dtlb_tlbelo0_plv),
    .csr_dtlb_tlbelo0_d(csr_dtlb_tlbelo0_d),
    .csr_dtlb_tlbelo0_v(csr_dtlb_tlbelo0_v),
    .csr_dtlb_tlbelo1_ppn(csr_dtlb_tlbelo1_ppn),
    .csr_dtlb_tlbelo1_g(csr_dtlb_tlbelo1_g),
    .csr_dtlb_tlbelo1_mat(csr_dtlb_tlbelo1_mat),
    .csr_dtlb_tlbelo1_plv(csr_dtlb_tlbelo1_plv),
    .csr_dtlb_tlbelo1_d(csr_dtlb_tlbelo1_d),
    .csr_dtlb_tlbelo1_v(csr_dtlb_tlbelo1_v),
    .csr_dtlb_tlbrefill_ctx(csr_dtlb_tlbrefill_ctx),
    .exu_dtlb_random_index(exu_dtlb_random_index),
    .csr_dtlb_tlbfill_vld_e(csr_dtlb_tlbfill_vld_e),
    
    // New TLB inputs
    .csr_dtlb_tlbidx_i_d(csr_dtlb_tlbidx_i_d),
    .csr_dtlb_asid_asid(csr_dtlb_asid_asid),
    .csr_dtlb_tlbwr_vld_e(csr_dtlb_tlbwr_vld_e),
    .exu_dtlb_tlbsrch_vld_e(exu_dtlb_tlbsrch_vld_e),
    .exu_dtlb_tlbsrch_vld_m(exu_dtlb_tlbsrch_vld_m),
    .exu_dtlb_invtlb_vld_e(exu_dtlb_invtlb_vld_e),
    .exu_dtlb_invtlb_op_e(exu_dtlb_invtlb_op_e),
    .exu_dtlb_invtlb_asid_e(exu_dtlb_invtlb_asid_e),
    .exu_dtlb_invtlb_vppn_e(exu_dtlb_invtlb_vppn_e),
    
    .csr_dtlb_crmd_plv(csr_dtlb_crmd_plv),
    
    // DTLB readback outputs (unused)
    .dtlb_csr_tlbidx_index(dtlb_csr_tlbidx_index),
    .dtlb_csr_tlbehi_vppn(dtlb_csr_tlbehi_vppn),
    .dtlb_csr_tlbelo_g(dtlb_csr_tlbelo_g),
    .dtlb_csr_tlbidx_ps(dtlb_csr_tlbidx_ps),
    .dtlb_csr_tlbidx_e(dtlb_csr_tlbidx_e),
    .dtlb_csr_tlbelo0_v(dtlb_csr_tlbelo0_v),
    .dtlb_csr_tlbelo0_d(dtlb_csr_tlbelo0_d),
    .dtlb_csr_tlbelo0_mat(dtlb_csr_tlbelo0_mat),
    .dtlb_csr_tlbelo0_plv(dtlb_csr_tlbelo0_plv),
    .dtlb_csr_tlbelo0_ppn(dtlb_csr_tlbelo0_ppn),
    .dtlb_csr_tlbelo1_v(dtlb_csr_tlbelo1_v),
    .dtlb_csr_tlbelo1_d(dtlb_csr_tlbelo1_d),
    .dtlb_csr_tlbelo1_mat(dtlb_csr_tlbelo1_mat),
    .dtlb_csr_tlbelo1_plv(dtlb_csr_tlbelo1_plv),
    .dtlb_csr_tlbelo1_ppn(dtlb_csr_tlbelo1_ppn),
    .dtlb_csr_asid_asid(dtlb_csr_asid_asid),
    
    // BIU interface
    .lsu_biu_rd_req_ls2(lsu_biu_rd_req_ls2),
    .lsu_biu_rd_addr_ls2(lsu_biu_rd_addr_ls2),
    .biu_lsu_rd_ack_ls2(biu_lsu_rd_ack_ls2),
    .biu_lsu_data_valid_ls3(biu_lsu_data_valid_ls3),
    .biu_lsu_data_ls3(biu_lsu_data_ls3),
    .biu_lsu_fault_ls3(biu_lsu_fault_ls3),
    .biu_lsu_fault_code_ls3(biu_lsu_fault_code_ls3),
    
    .lsu_biu_wr_req_ls2(lsu_biu_wr_req_ls2),
    .lsu_biu_wr_addr_ls2(lsu_biu_wr_addr_ls2),
    .lsu_biu_wr_data_ls2(lsu_biu_wr_data_ls2),
    .lsu_biu_wr_strb_ls2(lsu_biu_wr_strb_ls2),
    
    .biu_lsu_wr_ack_ls2(biu_lsu_wr_ack_ls2),
    .biu_lsu_wr_fin_ls3(biu_lsu_wr_fin_ls3),
    .biu_lsu_wr_fault_ls3(biu_lsu_wr_fault_ls3),
    .biu_lsu_wr_fault_code_ls3(biu_lsu_wr_fault_code_ls3)
);

// Clock generation
always #5 clk = ~clk;

// Test case parameters
reg [31:0] expected_addr;
reg [63:0] expected_data;
reg [7:0]  expected_strb;
integer test_count;
integer error_count;

integer ale_exception;

// Test summary variables
integer test_passed;
integer test_failed;

// Monitor for wr_fin signals
integer wr_fin_monitor_count;
integer wr_fin_check_error;

// With STB_BUFFER = 0 every store is strongly ordered: lsu_ecl_wr_fin_ls3
// comes in the B cycle or up to 2 cycles after it, never without a B.
integer b_age;
initial b_age = 100;
always @(negedge clk) begin
    #1;     // after the testbench tasks have driven this edge
    if (biu_lsu_wr_fin_ls3)
        b_age = 0;
    else if (b_age < 100)
        b_age = b_age + 1;
    if (lsu_ecl_wr_fin_ls3 === 1'b1 && b_age > 2) begin
        $display("[%0t] WR_FIN ERROR: lsu_ecl_wr_fin_ls3=1 without a B response", $time);
        wr_fin_check_error = wr_fin_check_error + 1;
    end
end

// Initialization
initial begin
    clk = 0;
    resetn = 0;
    
    // Initialize all inputs
    ecl_lsu_valid_e = 0;
    ecl_lsu_ibar_e = 0;
    ecl_lsu_dbar_e = 0;
    ecl_lsu_op_e = 0;
    ecl_lsu_base_e = 0;
    ecl_lsu_offset_e = 0;
    ecl_lsu_wdata_e = 0;
    
    biu_lsu_rd_ack_ls2 = 0;
    biu_lsu_data_valid_ls3 = 0;
    biu_lsu_data_ls3 = 0;
    biu_lsu_fault_ls3 = 0;
    biu_lsu_fault_code_ls3 = 0;
    
    biu_lsu_wr_ack_ls2 = 0;
    biu_lsu_wr_fin_ls3 = 0;
    biu_lsu_wr_fault_ls3 = 0;
    biu_lsu_wr_fault_code_ls3 = 0;
    
    // Initialize LL/SC CSR input
    csr_lsu_llb = 0;
    
    // Initialize new TLB inputs to 0
    csr_dtlb_tlbidx_i_d     = 1'b0;
    csr_dtlb_asid_asid      = 10'b0;
    csr_dtlb_tlbwr_vld_e    = 1'b0;
    exu_dtlb_tlbsrch_vld_e  = 1'b0;
    exu_dtlb_tlbsrch_vld_m  = 1'b0;
    exu_dtlb_invtlb_vld_e   = 1'b0;
    exu_dtlb_invtlb_op_e    = 5'b0;
    exu_dtlb_invtlb_asid_e  = 10'b0;
    exu_dtlb_invtlb_vppn_e  = 19'b0;
    csr_dtlb_crmd_plv       = 2'b0;
    
    test_count = 0;
    error_count = 0;
    test_passed = 0;
    test_failed = 0;
    
    ale_exception = 0;
    wr_fin_monitor_count = 0;
    wr_fin_check_error = 0;
    
    // Reset sequence
    #20 resetn = 1;
    @(posedge clk);
    
    $display("\n========================================");
    $display("Starting Store Operation Test with WSTRB-Data Relationship");
    $display("========================================\n");
    $display("Testing with updated c7blsu.v interface");
    $display("biu_lsu_wr_fin_ls3 (WR_FIN) signal test included");
    $display("lsu_ecl_wr_fin_ls3 ERROR will cause test fail");
    $display("LL/SC ports added: lsu_ecl_sc_fin_e, lsu_csr_llb_set_e, lsu_csr_llb_clr_e, csr_lsu_llb");
    $display("Missing ports connected: lsu_sc=0, csr_lsu_crmd_da=1, pg=0, dmw=0");
    $display("========================================\n");
    
    // Test Group 1: WSTRB for All Byte Positions
    test_all_byte_positions();
    
    // Test Group 2: Data Replication Patterns (commented out in original)
    //test_data_replication_patterns();
    
    // Test Group 3: WSTRB and Data Relationship
    test_wstrb_data_relationship_examples();
    
    // Test Group 4: Different Store Types WSTRB
    test_different_store_types();
    
    // Test Group 5: Boundary Cases and Special Addresses
    test_boundary_cases_examples();
    
    // Special test for wr_fin signal
    test_wr_fin_signal();
    
    // Test summary
    $display("\n========================================");
    $display("Test Complete");
    $display("Total Tests Executed: %0d", test_count);
    $display("Tests Passed: %0d", test_passed);
    $display("Tests Failed: %0d", test_failed);
    $display("WR_FIN Signals Monitored: %0d", wr_fin_monitor_count);
    $display("WR_FIN Check Errors: %0d", wr_fin_check_error);
    
    if (test_failed == 0 && wr_fin_check_error == 0) begin
        $display("All Tests Passed!\n");
        $display("\nPASS!\n");
        $display("\033[0;32m");
        $display("**************************************************");
        $display("*                                                *");
        $display("*      * * *       *        * * *     * * *      *");
        $display("*      *    *     * *      *         *           *");
        $display("*      * * *     *   *      * * *     * * *      *");
        $display("*      *        * * * *          *         *     *");
        $display("*      *       *       *    * * *     * * *      *");
        $display("*                                                *");
        $display("**************************************************");
        $display("\n");
        $display("\033[0m");
    end else begin
        $display("Some Tests Failed!\n");
        $display("\nFAIL!\n");
        $display("\033[0;31m");
        $display("**************************************************");
        $display("*                                                *");
        $display("*      * * *       *         ***      *          *");
        $display("*      *          * *         *       *          *");
        $display("*      * * *     *   *        *       *          *");
        $display("*      *        * * * *       *       *          *");
        $display("*      *       *       *     ***      * * *      *");
        $display("*                                                *");
        $display("**************************************************");
        $display("\n");
        $display("\033[0m");
    end
    $display("========================================\n");

    #100;
    $finish;
end

// ========================================
// Test Group 1: WSTRB for All Byte Positions
// ========================================

task test_all_byte_positions;
    begin
        $display("\n========================================");
        $display("Test Group 1: WSTRB for All Byte Positions");
        $display("========================================\n");
        
        // Test Byte Position 0
        test_byte_position_0();
        
        // Test Byte Position 1
        test_byte_position_1();
        
        // Test Byte Position 2
        test_byte_position_2();
        
        // Test Byte Position 3
        test_byte_position_3();
        
        // Test Byte Position 4
        test_byte_position_4();
        
        // Test Byte Position 5
        test_byte_position_5();
        
        // Test Byte Position 6
        test_byte_position_6();
        
        // Test Byte Position 7
        test_byte_position_7();
        
        $display("\n========================================");
        $display("Test Group 1 Completed: 8 tests");
        $display("========================================\n");
    end
endtask

task test_byte_position_0;
    reg [31:0] test_addr;
    reg [7:0]  test_data;
    integer local_error;
    
    begin
        local_error = 0;
        test_count = test_count + 1;
        test_addr = 32'h1000;
        test_data = 8'hA0;
        
        $display("\n[Test %0d] Store Byte at Address 0x%h (Byte Position 0)", 
                 test_count, test_addr);
        $display("  Base: 0x1000, Offset: 0x0, Data: 0x%h", test_data);
        
        // Send store byte request
        @(posedge clk);
        ecl_lsu_valid_e = 1;
        ecl_lsu_op_e = `LLSU_ST_B;
        ecl_lsu_base_e = 32'h1000;
        ecl_lsu_offset_e = 32'h0;
        ecl_lsu_wdata_e = {24'h0, test_data};
        
        @(posedge clk);
        ecl_lsu_valid_e = 0;
        
        // Wait for the write request (from the STB, one cycle after LS2)
        wait_wr_req();
        
        // Print address information
        $display("  Generated Address (LS2): 0x%h", lsu_biu_wr_addr_ls2);
        $display("  Address[2:0] = 3'b%b (Position 0)", lsu_biu_wr_addr_ls2[2:0]);
        
        // Expected wstrb for position 0
        expected_strb = 8'b00000001;
        
        local_error = verify_wstrb_and_check_data(test_data, 0);
        print_byte_analysis(lsu_biu_wr_strb_ls2, lsu_biu_wr_data_ls2);
        verify_wstrb_data_combination(lsu_biu_wr_strb_ls2, lsu_biu_wr_data_ls2);
        send_biu_response_with_wr_fin();
        
        // Display test result with detailed info
        if (local_error == 0 && wr_fin_check_error == 0) begin
            $display("  [Test %0d] PASS - Addr: 0x%h, Data: 0x%h, WSTRB: 0b%b", 
                     test_count, lsu_biu_wr_addr_ls2, 
                     lsu_biu_wr_data_ls2[7:0], lsu_biu_wr_strb_ls2);
            test_passed = test_passed + 1;
        end else begin
            $display("  [Test %0d] FAIL", test_count);
            test_failed = test_failed + 1;
        end
    end
endtask

task test_byte_position_1;
    reg [31:0] test_addr;
    reg [7:0]  test_data;
    integer local_error;
    
    begin
        local_error = 0;
        test_count = test_count + 1;
        test_addr = 32'h1001;
        test_data = 8'hA1;
        
        $display("\n[Test %0d] Store Byte at Address 0x%h (Byte Position 1)", 
                 test_count, test_addr);
        $display("  Base: 0x1000, Offset: 0x1, Data: 0x%h", test_data);
        
        // Send store byte request
        @(posedge clk);
        ecl_lsu_valid_e = 1;
        ecl_lsu_op_e = `LLSU_ST_B;
        ecl_lsu_base_e = 32'h1000;
        ecl_lsu_offset_e = 32'h1;
        ecl_lsu_wdata_e = {24'h0, test_data};
        
        @(posedge clk);
        ecl_lsu_valid_e = 0;
        
        // Wait for the write request (from the STB, one cycle after LS2)
        wait_wr_req();
        
        // Print address information
        $display("  Generated Address (LS2): 0x%h", lsu_biu_wr_addr_ls2);
        $display("  Address[2:0] = 3'b%b (Position 1)", lsu_biu_wr_addr_ls2[2:0]);
        
        // Expected wstrb for position 1
        expected_strb = 8'b00000010;
        
        local_error = verify_wstrb_and_check_data(test_data, 1);
        print_byte_analysis(lsu_biu_wr_strb_ls2, lsu_biu_wr_data_ls2);
        verify_wstrb_data_combination(lsu_biu_wr_strb_ls2, lsu_biu_wr_data_ls2);
        send_biu_response_with_wr_fin();
        
        // Display test result with detailed info
        if (local_error == 0 && wr_fin_check_error == 0) begin
            $display("  [Test %0d] PASS - Addr: 0x%h, Data: 0x%h, WSTRB: 0b%b", 
                     test_count, lsu_biu_wr_addr_ls2, 
                     lsu_biu_wr_data_ls2[15:8], lsu_biu_wr_strb_ls2);
            test_passed = test_passed + 1;
        end else begin
            $display("  [Test %0d] FAIL", test_count);
            test_failed = test_failed + 1;
        end
    end
endtask

task test_byte_position_2;
    reg [31:0] test_addr;
    reg [7:0]  test_data;
    integer local_error;
    
    begin
        local_error = 0;
        test_count = test_count + 1;
        test_addr = 32'h1002;
        test_data = 8'hA2;
        
        $display("\n[Test %0d] Store Byte at Address 0x%h (Byte Position 2)", 
                 test_count, test_addr);
        $display("  Base: 0x1000, Offset: 0x2, Data: 0x%h", test_data);
        
        // Send store byte request
        @(posedge clk);
        ecl_lsu_valid_e = 1;
        ecl_lsu_op_e = `LLSU_ST_B;
        ecl_lsu_base_e = 32'h1000;
        ecl_lsu_offset_e = 32'h2;
        ecl_lsu_wdata_e = {24'h0, test_data};
        
        @(posedge clk);
        ecl_lsu_valid_e = 0;
        
        // Wait for the write request (from the STB, one cycle after LS2)
        wait_wr_req();
        
        // Print address information
        $display("  Generated Address (LS2): 0x%h", lsu_biu_wr_addr_ls2);
        $display("  Address[2:0] = 3'b%b (Position 2)", lsu_biu_wr_addr_ls2[2:0]);
        
        // Expected wstrb for position 2
        expected_strb = 8'b00000100;
        
        local_error = verify_wstrb_and_check_data(test_data, 2);
        print_byte_analysis(lsu_biu_wr_strb_ls2, lsu_biu_wr_data_ls2);
        verify_wstrb_data_combination(lsu_biu_wr_strb_ls2, lsu_biu_wr_data_ls2);
        send_biu_response_with_wr_fin();
        
        // Display test result with detailed info
        if (local_error == 0 && wr_fin_check_error == 0) begin
            $display("  [Test %0d] PASS - Addr: 0x%h, Data: 0x%h, WSTRB: 0b%b", 
                     test_count, lsu_biu_wr_addr_ls2, 
                     lsu_biu_wr_data_ls2[23:16], lsu_biu_wr_strb_ls2);
            test_passed = test_passed + 1;
        end else begin
            $display("  [Test %0d] FAIL", test_count);
            test_failed = test_failed + 1;
        end
    end
endtask

task test_byte_position_3;
    reg [31:0] test_addr;
    reg [7:0]  test_data;
    integer local_error;
    
    begin
        local_error = 0;
        test_count = test_count + 1;
        test_addr = 32'h1003;
        test_data = 8'hA3;
        
        $display("\n[Test %0d] Store Byte at Address 0x%h (Byte Position 3)", 
                 test_count, test_addr);
        $display("  Base: 0x1000, Offset: 0x3, Data: 0x%h", test_data);
        
        // Send store byte request
        @(posedge clk);
        ecl_lsu_valid_e = 1;
        ecl_lsu_op_e = `LLSU_ST_B;
        ecl_lsu_base_e = 32'h1000;
        ecl_lsu_offset_e = 32'h3;
        ecl_lsu_wdata_e = {24'h0, test_data};
        
        @(posedge clk);
        ecl_lsu_valid_e = 0;
        
        // Wait for the write request (from the STB, one cycle after LS2)
        wait_wr_req();
        
        // Print address information
        $display("  Generated Address (LS2): 0x%h", lsu_biu_wr_addr_ls2);
        $display("  Address[2:0] = 3'b%b (Position 3)", lsu_biu_wr_addr_ls2[2:0]);
        
        // Expected wstrb for position 3
        expected_strb = 8'b00001000;
        
        local_error = verify_wstrb_and_check_data(test_data, 3);
        print_byte_analysis(lsu_biu_wr_strb_ls2, lsu_biu_wr_data_ls2);
        verify_wstrb_data_combination(lsu_biu_wr_strb_ls2, lsu_biu_wr_data_ls2);
        send_biu_response_with_wr_fin();
        
        // Display test result with detailed info
        if (local_error == 0 && wr_fin_check_error == 0) begin
            $display("  [Test %0d] PASS - Addr: 0x%h, Data: 0x%h, WSTRB: 0b%b", 
                     test_count, lsu_biu_wr_addr_ls2, 
                     lsu_biu_wr_data_ls2[31:24], lsu_biu_wr_strb_ls2);
            test_passed = test_passed + 1;
        end else begin
            $display("  [Test %0d] FAIL", test_count);
            test_failed = test_failed + 1;
        end
    end
endtask

task test_byte_position_4;
    reg [31:0] test_addr;
    reg [7:0]  test_data;
    integer local_error;
    
    begin
        local_error = 0;
        test_count = test_count + 1;
        test_addr = 32'h1004;
        test_data = 8'hA4;
        
        $display("\n[Test %0d] Store Byte at Address 0x%h (Byte Position 4)", 
                 test_count, test_addr);
        $display("  Base: 0x1000, Offset: 0x4, Data: 0x%h", test_data);
        
        // Send store byte request
        @(posedge clk);
        ecl_lsu_valid_e = 1;
        ecl_lsu_op_e = `LLSU_ST_B;
        ecl_lsu_base_e = 32'h1000;
        ecl_lsu_offset_e = 32'h4;
        ecl_lsu_wdata_e = {24'h0, test_data};
        
        @(posedge clk);
        ecl_lsu_valid_e = 0;
        
        // Wait for the write request (from the STB, one cycle after LS2)
        wait_wr_req();
        
        // Print address information
        $display("  Generated Address (LS2): 0x%h", lsu_biu_wr_addr_ls2);
        $display("  Address[2:0] = 3'b%b (Position 4)", lsu_biu_wr_addr_ls2[2:0]);
        
        // Expected wstrb for position 4
        expected_strb = 8'b00010000;
        
        local_error = verify_wstrb_and_check_data(test_data, 4);
        print_byte_analysis(lsu_biu_wr_strb_ls2, lsu_biu_wr_data_ls2);
        verify_wstrb_data_combination(lsu_biu_wr_strb_ls2, lsu_biu_wr_data_ls2);
        send_biu_response_with_wr_fin();
        
        // Display test result with detailed info
        if (local_error == 0 && wr_fin_check_error == 0) begin
            $display("  [Test %0d] PASS - Addr: 0x%h, Data: 0x%h, WSTRB: 0b%b", 
                     test_count, lsu_biu_wr_addr_ls2, 
                     lsu_biu_wr_data_ls2[39:32], lsu_biu_wr_strb_ls2);
            test_passed = test_passed + 1;
        end else begin
            $display("  [Test %0d] FAIL", test_count);
            test_failed = test_failed + 1;
        end
    end
endtask

task test_byte_position_5;
    reg [31:0] test_addr;
    reg [7:0]  test_data;
    integer local_error;
    
    begin
        local_error = 0;
        test_count = test_count + 1;
        test_addr = 32'h1005;
        test_data = 8'hA5;
        
        $display("\n[Test %0d] Store Byte at Address 0x%h (Byte Position 5)", 
                 test_count, test_addr);
        $display("  Base: 0x1000, Offset: 0x5, Data: 0x%h", test_data);
        
        // Send store byte request
        @(posedge clk);
        ecl_lsu_valid_e = 1;
        ecl_lsu_op_e = `LLSU_ST_B;
        ecl_lsu_base_e = 32'h1000;
        ecl_lsu_offset_e = 32'h5;
        ecl_lsu_wdata_e = {24'h0, test_data};
        
        @(posedge clk);
        ecl_lsu_valid_e = 0;
        
        // Wait for the write request (from the STB, one cycle after LS2)
        wait_wr_req();
        
        // Print address information
        $display("  Generated Address (LS2): 0x%h", lsu_biu_wr_addr_ls2);
        $display("  Address[2:0] = 3'b%b (Position 5)", lsu_biu_wr_addr_ls2[2:0]);
        
        // Expected wstrb for position 5
        expected_strb = 8'b00100000;
        
        local_error = verify_wstrb_and_check_data(test_data, 5);
        print_byte_analysis(lsu_biu_wr_strb_ls2, lsu_biu_wr_data_ls2);
        verify_wstrb_data_combination(lsu_biu_wr_strb_ls2, lsu_biu_wr_data_ls2);
        send_biu_response_with_wr_fin();
        
        // Display test result with detailed info
        if (local_error == 0 && wr_fin_check_error == 0) begin
            $display("  [Test %0d] PASS - Addr: 0x%h, Data: 0x%h, WSTRB: 0b%b", 
                     test_count, lsu_biu_wr_addr_ls2, 
                     lsu_biu_wr_data_ls2[47:40], lsu_biu_wr_strb_ls2);
            test_passed = test_passed + 1;
        end else begin
            $display("  [Test %0d] FAIL", test_count);
            test_failed = test_failed + 1;
        end
    end
endtask

task test_byte_position_6;
    reg [31:0] test_addr;
    reg [7:0]  test_data;
    integer local_error;
    
    begin
        local_error = 0;
        test_count = test_count + 1;
        test_addr = 32'h1006;
        test_data = 8'hA6;
        
        $display("\n[Test %0d] Store Byte at Address 0x%h (Byte Position 6)", 
                 test_count, test_addr);
        $display("  Base: 0x1000, Offset: 0x6, Data: 0x%h", test_data);
        
        // Send store byte request
        @(posedge clk);
        ecl_lsu_valid_e = 1;
        ecl_lsu_op_e = `LLSU_ST_B;
        ecl_lsu_base_e = 32'h1000;
        ecl_lsu_offset_e = 32'h6;
        ecl_lsu_wdata_e = {24'h0, test_data};
        
        @(posedge clk);
        ecl_lsu_valid_e = 0;
        
        // Wait for the write request (from the STB, one cycle after LS2)
        wait_wr_req();
        
        // Print address information
        $display("  Generated Address (LS2): 0x%h", lsu_biu_wr_addr_ls2);
        $display("  Address[2:0] = 3'b%b (Position 6)", lsu_biu_wr_addr_ls2[2:0]);
        
        // Expected wstrb for position 6
        expected_strb = 8'b01000000;
        
        local_error = verify_wstrb_and_check_data(test_data, 6);
        print_byte_analysis(lsu_biu_wr_strb_ls2, lsu_biu_wr_data_ls2);
        verify_wstrb_data_combination(lsu_biu_wr_strb_ls2, lsu_biu_wr_data_ls2);
        send_biu_response_with_wr_fin();
        
        // Display test result with detailed info
        if (local_error == 0 && wr_fin_check_error == 0) begin
            $display("  [Test %0d] PASS - Addr: 0x%h, Data: 0x%h, WSTRB: 0b%b", 
                     test_count, lsu_biu_wr_addr_ls2, 
                     lsu_biu_wr_data_ls2[55:48], lsu_biu_wr_strb_ls2);
            test_passed = test_passed + 1;
        end else begin
            $display("  [Test %0d] FAIL", test_count);
            test_failed = test_failed + 1;
        end
    end
endtask

task test_byte_position_7;
    reg [31:0] test_addr;
    reg [7:0]  test_data;
    integer local_error;
    
    begin
        local_error = 0;
        test_count = test_count + 1;
        test_addr = 32'h1007;
        test_data = 8'hA7;
        
        $display("\n[Test %0d] Store Byte at Address 0x%h (Byte Position 7)", 
                 test_count, test_addr);
        $display("  Base: 0x1000, Offset: 0x7, Data: 0x%h", test_data);
        
        // Send store byte request
        @(posedge clk);
        ecl_lsu_valid_e = 1;
        ecl_lsu_op_e = `LLSU_ST_B;
        ecl_lsu_base_e = 32'h1000;
        ecl_lsu_offset_e = 32'h7;
        ecl_lsu_wdata_e = {24'h0, test_data};
        
        @(posedge clk);
        ecl_lsu_valid_e = 0;
        
        // Wait for the write request (from the STB, one cycle after LS2)
        wait_wr_req();
        
        // Print address information
        $display("  Generated Address (LS2): 0x%h", lsu_biu_wr_addr_ls2);
        $display("  Address[2:0] = 3'b%b (Position 7)", lsu_biu_wr_addr_ls2[2:0]);
        
        // Expected wstrb for position 7
        expected_strb = 8'b10000000;
        
        local_error = verify_wstrb_and_check_data(test_data, 7);
        print_byte_analysis(lsu_biu_wr_strb_ls2, lsu_biu_wr_data_ls2);
        verify_wstrb_data_combination(lsu_biu_wr_strb_ls2, lsu_biu_wr_data_ls2);
        send_biu_response_with_wr_fin();
        
        // Display test result with detailed info
        if (local_error == 0 && wr_fin_check_error == 0) begin
            $display("  [Test %0d] PASS - Addr: 0x%h, Data: 0x%h, WSTRB: 0b%b", 
                     test_count, lsu_biu_wr_addr_ls2, 
                     lsu_biu_wr_data_ls2[63:56], lsu_biu_wr_strb_ls2);
            test_passed = test_passed + 1;
        end else begin
            $display("  [Test %0d] FAIL", test_count);
            test_failed = test_failed + 1;
        end
    end
endtask

// ========================================
// Test Group 3: WSTRB and Data Relationship
// ========================================

task test_wstrb_data_relationship_examples;
    begin
        $display("\n========================================");
        $display("Test Group 3: WSTRB and Data Relationship");
        $display("========================================\n");
        
        // Example 1: SB at unaligned address
        test_sb_unaligned_example();
        
        // Example 2: SH at unaligned address
        test_sh_unaligned_example();
        
        // Example 3: SW at unaligned address
        test_sw_unaligned_example();
        
        $display("\n========================================");
        $display("Test Group 3 Completed: 3 tests");
        $display("========================================\n");
    end
endtask

task test_sb_unaligned_example;
    reg [31:0] test_addr;
    reg [31:0] test_wdata;
    integer local_error;
    
    begin
        local_error = 0;
        test_count = test_count + 1;
        test_addr = 32'h3003;
        test_wdata = 32'h00000077;
        
        $display("\n[Test %0d] Store Byte (SB) at Unaligned Address 0x%h (Offset 3)", 
                 test_count, test_addr);
        $display("  Data: 0x%h", test_wdata);
        
        @(posedge clk);
        ecl_lsu_valid_e = 1;
        ecl_lsu_op_e = `LLSU_ST_B;
        ecl_lsu_base_e = 32'h3000;
        ecl_lsu_offset_e = 32'h3;
        ecl_lsu_wdata_e = test_wdata;
        
        @(posedge clk);
        ecl_lsu_valid_e = 0;
        
        // Wait for the write request (from the STB, one cycle after LS2)
        wait_wr_req();
        
        // Print address information
        $display("  Generated Address (LS2): 0x%h", lsu_biu_wr_addr_ls2);
        $display("  Address[2:0] = 3'b%b (Position 3)", lsu_biu_wr_addr_ls2[2:0]);
        
        expected_strb = 8'b00001000;
        
        $display("  Expected wstrb: 0b%b", expected_strb);
        $display("  Actual wstrb:   0b%b", lsu_biu_wr_strb_ls2);
        
        if (lsu_biu_wr_strb_ls2 !== expected_strb) begin
            $display("  ERROR: WSTRB mismatch!");
            local_error = 1;
        end
        
        print_byte_analysis(lsu_biu_wr_strb_ls2, lsu_biu_wr_data_ls2);
        verify_wstrb_data_combination(lsu_biu_wr_strb_ls2, lsu_biu_wr_data_ls2);
        send_biu_response_with_wr_fin();
        
        // Display test result with detailed info
        if (local_error == 0 && wr_fin_check_error == 0) begin
            $display("  [Test %0d] PASS - Addr: 0x%h, Data: 0x%h, WSTRB: 0b%b", 
                     test_count, lsu_biu_wr_addr_ls2, 
                     lsu_biu_wr_data_ls2[31:24], lsu_biu_wr_strb_ls2);
            test_passed = test_passed + 1;
        end else begin
            $display("  [Test %0d] FAIL", test_count);
            test_failed = test_failed + 1;
        end
    end
endtask

task test_sh_unaligned_example;
    reg [31:0] test_addr;
    reg [31:0] test_wdata;
    integer local_error;
    
    begin
        local_error = 0;
        test_count = test_count + 1;
        test_addr = 32'h3002;
        test_wdata = 32'h00000077;
        
        $display("\n[Test %0d] Store Halfword (SH) at Unaligned Address 0x%h (Offset 2)", 
                 test_count, test_addr);
        $display("  Data: 0x%h", test_wdata);
        
        @(posedge clk);
        ecl_lsu_valid_e = 1;
        ecl_lsu_op_e = `LLSU_ST_H;
        ecl_lsu_base_e = 32'h3000;
        ecl_lsu_offset_e = 32'h2;
        ecl_lsu_wdata_e = test_wdata;
        
        @(posedge clk);
        ecl_lsu_valid_e = 0;
        
        // Wait for the write request (from the STB, one cycle after LS2)
        wait_wr_req();
        
        // Print address information
        $display("  Generated Address (LS2): 0x%h", lsu_biu_wr_addr_ls2);
        $display("  Address[2:0] = 3'b%b (Position 2-3)", lsu_biu_wr_addr_ls2[2:0]);
        
        expected_strb = 8'b00001100;
        
        $display("  Expected wstrb: 0b%b", expected_strb);
        $display("  Actual wstrb:   0b%b", lsu_biu_wr_strb_ls2);
        
        if (lsu_biu_wr_strb_ls2 !== expected_strb) begin
            $display("  ERROR: WSTRB mismatch!");
            local_error = 1;
        end
        
        print_byte_analysis(lsu_biu_wr_strb_ls2, lsu_biu_wr_data_ls2);
        verify_wstrb_data_combination(lsu_biu_wr_strb_ls2, lsu_biu_wr_data_ls2);
        send_biu_response_with_wr_fin();
        
        // Display test result with detailed info
        if (local_error == 0 && wr_fin_check_error == 0) begin
            $display("  [Test %0d] PASS - Addr: 0x%h, Data: 0x%h, WSTRB: 0b%b", 
                     test_count, lsu_biu_wr_addr_ls2, 
                     lsu_biu_wr_data_ls2[23:16], lsu_biu_wr_strb_ls2);
            test_passed = test_passed + 1;
        end else begin
            $display("  [Test %0d] FAIL", test_count);
            test_failed = test_failed + 1;
        end
    end
endtask

task test_sw_unaligned_example;
    reg [31:0] test_addr;
    reg [31:0] test_wdata;
    integer local_error;
    
    begin
        local_error = 0;
        test_count = test_count + 1;
        test_addr = 32'h3001;
        test_wdata = 32'h00000077;
        
        $display("\n[Test %0d] Store Word (SW) at Unaligned Address 0x%h (Offset 1)", 
                 test_count, test_addr);
        $display("  Data: 0x%h", test_wdata);
        
        @(posedge clk);
        ecl_lsu_valid_e = 1;
        ecl_lsu_op_e = `LLSU_ST_W;
        ecl_lsu_base_e = 32'h3000;
        ecl_lsu_offset_e = 32'h1;
        ecl_lsu_wdata_e = test_wdata;
        
        @(posedge clk);
        ecl_lsu_valid_e = 0;
        
        // ALE in E: the store is dropped, no write request may follow
        repeat(10) begin
            @(negedge clk);
            if (lsu_biu_wr_req_ls2 !== 1'b0 || lsu_ecl_wr_fin_ls3 !== 1'b0) begin
                $display("  ERROR: write request or wr_fin after an ALE");
                local_error = 1;
            end
        end
        
        if (ale_exception !== 1) begin
            $display("  ERROR: ALE exception should be triggered!");
            local_error = 1;
        end    
        
        ale_exception = 0;
        
        // Display test result with detailed info
        if (local_error == 0 && wr_fin_check_error == 0) begin
            $display("  [Test %0d] PASS - Addr: 0x%h, ALE exception correctly triggered, no write", 
                     test_count, test_addr);
            test_passed = test_passed + 1;
        end else begin
            $display("  [Test %0d] FAIL", test_count);
            test_failed = test_failed + 1;
        end
    end
endtask

// ========================================
// Test Group 4: Different Store Types WSTRB
// ========================================

task test_different_store_types;
    begin
        $display("\n========================================");
        $display("Test Group 4: Different Store Types WSTRB");
        $display("========================================\n");
        
        // Test SB at different alignments
        test_sb_aligned_0();
        test_sb_aligned_4();
        
        // Test SH at different alignments
        test_sh_aligned_0();
        test_sh_aligned_2();
        
        // Test SW at different alignments
        test_sw_aligned_0();
        test_sw_aligned_4();
        
        $display("\n========================================");
        $display("Test Group 4 Completed: 7 tests");
        $display("========================================\n");
    end
endtask

task test_sb_aligned_0;
    reg [31:0] test_addr;
    integer local_error;
    
    begin
        local_error = 0;
        test_count = test_count + 1;
        test_addr = 32'h4000;
        
        $display("\n[Test %0d] Store Byte (SB) Aligned at Address 0x%h", 
                 test_count, test_addr);
        
        @(posedge clk);
        ecl_lsu_valid_e = 1;
        ecl_lsu_op_e = `LLSU_ST_B;
        ecl_lsu_base_e = 32'h4000;
        ecl_lsu_offset_e = 32'h0;
        ecl_lsu_wdata_e = 32'h11223344;
        
        @(posedge clk);
        ecl_lsu_valid_e = 0;
        
        // Wait for the write request (from the STB, one cycle after LS2)
        wait_wr_req();
        
        $display("  Generated Address (LS2): 0x%h", lsu_biu_wr_addr_ls2);
        $display("  Address[2:0] = 3'b%b (Position 0)", lsu_biu_wr_addr_ls2[2:0]);
        
        expected_strb = 8'b00000001;
        
        $display("  Expected wstrb: 0b%b", expected_strb);
        $display("  Actual wstrb:   0b%b", lsu_biu_wr_strb_ls2);
        
        if (lsu_biu_wr_strb_ls2 !== expected_strb) begin
            $display("  ERROR: WSTRB mismatch!");
            local_error = 1;
        end
        
        print_byte_analysis(lsu_biu_wr_strb_ls2, lsu_biu_wr_data_ls2);
        send_biu_response_with_wr_fin();
        
        // Display test result with detailed info
        if (local_error == 0 && wr_fin_check_error == 0) begin
            $display("  [Test %0d] PASS - Addr: 0x%h, Data: 0x%h, WSTRB: 0b%b", 
                     test_count, lsu_biu_wr_addr_ls2, 
                     lsu_biu_wr_data_ls2[7:0], lsu_biu_wr_strb_ls2);
            test_passed = test_passed + 1;
        end else begin
            $display("  [Test %0d] FAIL", test_count);
            test_failed = test_failed + 1;
        end
    end
endtask

task test_sb_aligned_4;
    reg [31:0] test_addr;
    integer local_error;
    
    begin
        local_error = 0;
        test_count = test_count + 1;
        test_addr = 32'h4004;
        
        $display("\n[Test %0d] Store Byte (SB) at Address 0x%h (Upper 32-bit region)", 
                 test_count, test_addr);
        
        @(posedge clk);
        ecl_lsu_valid_e = 1;
        ecl_lsu_op_e = `LLSU_ST_B;
        ecl_lsu_base_e = 32'h4000;
        ecl_lsu_offset_e = 32'h4;
        ecl_lsu_wdata_e = 32'h11223344;
        
        @(posedge clk);
        ecl_lsu_valid_e = 0;
        
        // Wait for the write request (from the STB, one cycle after LS2)
        wait_wr_req();
        
        $display("  Generated Address (LS2): 0x%h", lsu_biu_wr_addr_ls2);
        $display("  Address[2:0] = 3'b%b (Position 4)", lsu_biu_wr_addr_ls2[2:0]);
        $display("  Note: Crossing to upper 32-bit region");
        
        expected_strb = 8'b00010000;
        
        $display("  Expected wstrb: 0b%b", expected_strb);
        $display("  Actual wstrb:   0b%b", lsu_biu_wr_strb_ls2);
        
        if (lsu_biu_wr_strb_ls2 !== expected_strb) begin
            $display("  ERROR: WSTRB mismatch!");
            local_error = 1;
        end
        
        print_byte_analysis(lsu_biu_wr_strb_ls2, lsu_biu_wr_data_ls2);
        send_biu_response_with_wr_fin();
        
        // Display test result with detailed info
        if (local_error == 0 && wr_fin_check_error == 0) begin
            $display("  [Test %0d] PASS - Addr: 0x%h, Data: 0x%h, WSTRB: 0b%b", 
                     test_count, lsu_biu_wr_addr_ls2, 
                     lsu_biu_wr_data_ls2[39:32], lsu_biu_wr_strb_ls2);
            test_passed = test_passed + 1;
        end else begin
            $display("  [Test %0d] FAIL", test_count);
            test_failed = test_failed + 1;
        end
    end
endtask

task test_sh_aligned_0;
    reg [31:0] test_addr;
    integer local_error;
    
    begin
        local_error = 0;
        test_count = test_count + 1;
        test_addr = 32'h4100;
        
        $display("\n[Test %0d] Store Halfword (SH) Aligned at Address 0x%h", 
                 test_count, test_addr);
        
        @(posedge clk);
        ecl_lsu_valid_e = 1;
        ecl_lsu_op_e = `LLSU_ST_H;
        ecl_lsu_base_e = 32'h4100;
        ecl_lsu_offset_e = 32'h0;
        ecl_lsu_wdata_e = 32'h11223344;
        
        @(posedge clk);
        ecl_lsu_valid_e = 0;
        
        // Wait for the write request (from the STB, one cycle after LS2)
        wait_wr_req();
        
        $display("  Generated Address (LS2): 0x%h", lsu_biu_wr_addr_ls2);
        $display("  Address[2:0] = 3'b%b (Position 0-1)", lsu_biu_wr_addr_ls2[2:0]);
        
        expected_strb = 8'b00000011;
        
        $display("  Expected wstrb: 0b%b", expected_strb);
        $display("  Actual wstrb:   0b%b", lsu_biu_wr_strb_ls2);
        
        if (lsu_biu_wr_strb_ls2 !== expected_strb) begin
            $display("  ERROR: WSTRB mismatch!");
            local_error = 1;
        end
        
        print_byte_analysis(lsu_biu_wr_strb_ls2, lsu_biu_wr_data_ls2);
        send_biu_response_with_wr_fin();
        
        // Display test result with detailed info
        if (local_error == 0 && wr_fin_check_error == 0) begin
            $display("  [Test %0d] PASS - Addr: 0x%h, Data: 0x%h, WSTRB: 0b%b", 
                     test_count, lsu_biu_wr_addr_ls2, 
                     lsu_biu_wr_data_ls2[15:0], lsu_biu_wr_strb_ls2);
            test_passed = test_passed + 1;
        end else begin
            $display("  [Test %0d] FAIL", test_count);
            test_failed = test_failed + 1;
        end
    end
endtask

task test_sh_aligned_2;
    reg [31:0] test_addr;
    integer local_error;
    
    begin
        local_error = 0;
        test_count = test_count + 1;
        test_addr = 32'h4102;
        
        $display("\n[Test %0d] Store Halfword (SH) at Address 0x%h (Unaligned)", 
                 test_count, test_addr);
        
        @(posedge clk);
        ecl_lsu_valid_e = 1;
        ecl_lsu_op_e = `LLSU_ST_H;
        ecl_lsu_base_e = 32'h4100;
        ecl_lsu_offset_e = 32'h2;
        ecl_lsu_wdata_e = 32'h11223344;
        
        @(posedge clk);
        ecl_lsu_valid_e = 0;
        
        // Wait for the write request (from the STB, one cycle after LS2)
        wait_wr_req();
        
        $display("  Generated Address (LS2): 0x%h", lsu_biu_wr_addr_ls2);
        $display("  Address[2:0] = 3'b%b (Position 2-3)", lsu_biu_wr_addr_ls2[2:0]);
        
        expected_strb = 8'b00001100;
        
        $display("  Expected wstrb: 0b%b", expected_strb);
        $display("  Actual wstrb:   0b%b", lsu_biu_wr_strb_ls2);
        
        if (lsu_biu_wr_strb_ls2 !== expected_strb) begin
            $display("  ERROR: WSTRB mismatch!");
            local_error = 1;
        end
        
        print_byte_analysis(lsu_biu_wr_strb_ls2, lsu_biu_wr_data_ls2);
        send_biu_response_with_wr_fin();
        
        // Display test result with detailed info
        if (local_error == 0 && wr_fin_check_error == 0) begin
            $display("  [Test %0d] PASS - Addr: 0x%h, Data: 0x%h, WSTRB: 0b%b", 
                     test_count, lsu_biu_wr_addr_ls2, 
                     lsu_biu_wr_data_ls2[31:16], lsu_biu_wr_strb_ls2);
            test_passed = test_passed + 1;
        end else begin
            $display("  [Test %0d] FAIL", test_count);
            test_failed = test_failed + 1;
        end
    end
endtask

task test_sw_aligned_0;
    reg [31:0] test_addr;
    integer local_error;
    
    begin
        local_error = 0;
        test_count = test_count + 1;
        test_addr = 32'h4200;
        
        $display("\n[Test %0d] Store Word (SW) Aligned at Address 0x%h", 
                 test_count, test_addr);
        
        @(posedge clk);
        ecl_lsu_valid_e = 1;
        ecl_lsu_op_e = `LLSU_ST_W;
        ecl_lsu_base_e = 32'h4200;
        ecl_lsu_offset_e = 32'h0;
        ecl_lsu_wdata_e = 32'h11223344;
        
        @(posedge clk);
        ecl_lsu_valid_e = 0;
        
        // Wait for the write request (from the STB, one cycle after LS2)
        wait_wr_req();
        
        $display("  Generated Address (LS2): 0x%h", lsu_biu_wr_addr_ls2);
        $display("  Address[2:0] = 3'b%b (Position 0-3)", lsu_biu_wr_addr_ls2[2:0]);
        
        expected_strb = 8'b00001111;
        
        $display("  Expected wstrb: 0b%b", expected_strb);
        $display("  Actual wstrb:   0b%b", lsu_biu_wr_strb_ls2);
        
        if (lsu_biu_wr_strb_ls2 !== expected_strb) begin
            $display("  ERROR: WSTRB mismatch!");
            local_error = 1;
        end
        
        print_byte_analysis(lsu_biu_wr_strb_ls2, lsu_biu_wr_data_ls2);
        send_biu_response_with_wr_fin();
        
        // Display test result with detailed info
        if (local_error == 0 && wr_fin_check_error == 0) begin
            $display("  [Test %0d] PASS - Addr: 0x%h, Data: 0x%h, WSTRB: 0b%b", 
                     test_count, lsu_biu_wr_addr_ls2, 
                     lsu_biu_wr_data_ls2[31:0], lsu_biu_wr_strb_ls2);
            test_passed = test_passed + 1;
        end else begin
            $display("  [Test %0d] FAIL", test_count);
            test_failed = test_failed + 1;
        end
    end
endtask

task test_sw_aligned_4;
    reg [31:0] test_addr;
    integer local_error;
    
    begin
        local_error = 0;
        test_count = test_count + 1;
        test_addr = 32'h4204;
        
        $display("\n[Test %0d] Store Word (SW) at Address 0x%h (Unaligned)", 
                 test_count, test_addr);
        
        @(posedge clk);
        ecl_lsu_valid_e = 1;
        ecl_lsu_op_e = `LLSU_ST_W;
        ecl_lsu_base_e = 32'h4200;
        ecl_lsu_offset_e = 32'h4;
        ecl_lsu_wdata_e = 32'h11223344;
        
        @(posedge clk);
        ecl_lsu_valid_e = 0;
        
        // Wait for the write request (from the STB, one cycle after LS2)
        wait_wr_req();
        
        $display("  Generated Address (LS2): 0x%h", lsu_biu_wr_addr_ls2);
        $display("  Address[2:0] = 3'b%b (Position 4-7)", lsu_biu_wr_addr_ls2[2:0]);
        
        expected_strb = 8'b11110000;
        
        $display("  Expected wstrb: 0b%b", expected_strb);
        $display("  Actual wstrb:   0b%b", lsu_biu_wr_strb_ls2);
        
        if (lsu_biu_wr_strb_ls2 !== expected_strb) begin
            $display("  ERROR: WSTRB mismatch!");
            local_error = 1;
        end
        
        print_byte_analysis(lsu_biu_wr_strb_ls2, lsu_biu_wr_data_ls2);
        send_biu_response_with_wr_fin();
        
        // Display test result with detailed info
        if (local_error == 0 && wr_fin_check_error == 0) begin
            $display("  [Test %0d] PASS - Addr: 0x%h, Data: 0x%h, WSTRB: 0b%b", 
                     test_count, lsu_biu_wr_addr_ls2, 
                     lsu_biu_wr_data_ls2[63:32], lsu_biu_wr_strb_ls2);
            test_passed = test_passed + 1;
        end else begin
            $display("  [Test %0d] FAIL", test_count);
            test_failed = test_failed + 1;
        end
    end
endtask

// ========================================
// Test Group 5: Boundary Cases and Special Addresses
// ========================================

task test_boundary_cases_examples;
    begin
        $display("\n========================================");
        $display("Test Group 5: Boundary Cases and Special Addresses");
        $display("========================================\n");
        
        // Test 1: 32-bit boundary
        test_32bit_boundary();
        
        // Test 2: Crossing 32-bit boundary
        test_cross_32bit_boundary();
        
        // Test 3: High address test
        test_high_address();
        
        $display("\n========================================");
        $display("Test Group 5 Completed: 3 tests");
        $display("========================================\n");
    end
endtask

task test_32bit_boundary;
    reg [31:0] test_addr;
    integer local_error;
    
    begin
        local_error = 0;
        test_count = test_count + 1;
        test_addr = 32'h5003;
        
        $display("\n[Test %0d] Store Byte at 32-bit Boundary Address 0x%h", 
                 test_count, test_addr);
        
        @(posedge clk);
        ecl_lsu_valid_e = 1;
        ecl_lsu_op_e = `LLSU_ST_B;
        ecl_lsu_base_e = 32'h5000;
        ecl_lsu_offset_e = 32'h3;
        ecl_lsu_wdata_e = 32'h000000AA;
        
        @(posedge clk);
        ecl_lsu_valid_e = 0;
        
        // Wait for the write request (from the STB, one cycle after LS2)
        wait_wr_req();
        
        $display("  Generated Address (LS2): 0x%h", lsu_biu_wr_addr_ls2);
        $display("  Address[2:0] = 3'b%b (Position 3)", lsu_biu_wr_addr_ls2[2:0]);
        $display("  This is the last byte of lower 32-bit region");
        
        expected_strb = 8'b00001000;
        
        $display("  Expected wstrb: 0b%b", expected_strb);
        $display("  Actual wstrb:   0b%b", lsu_biu_wr_strb_ls2);
        
        if (lsu_biu_wr_strb_ls2 !== expected_strb) begin
            $display("  ERROR: WSTRB mismatch!");
            local_error = 1;
        end
        
        print_byte_analysis(lsu_biu_wr_strb_ls2, lsu_biu_wr_data_ls2);
        send_biu_response_with_wr_fin();
        
        // Display test result with detailed info
        if (local_error == 0 && wr_fin_check_error == 0) begin
            $display("  [Test %0d] PASS - Addr: 0x%h, Data: 0x%h, WSTRB: 0b%b", 
                     test_count, lsu_biu_wr_addr_ls2, 
                     lsu_biu_wr_data_ls2[31:24], lsu_biu_wr_strb_ls2);
            test_passed = test_passed + 1;
        end else begin
            $display("  [Test %0d] FAIL", test_count);
            test_failed = test_failed + 1;
        end
    end
endtask

task test_cross_32bit_boundary;
    reg [31:0] test_addr;
    integer local_error;
    
    begin
        local_error = 0;
        test_count = test_count + 1;
        test_addr = 32'h5004;
        
        $display("\n[Test %0d] Store Byte crossing 32-bit Boundary at Address 0x%h", 
                 test_count, test_addr);
        
        @(posedge clk);
        ecl_lsu_valid_e = 1;
        ecl_lsu_op_e = `LLSU_ST_B;
        ecl_lsu_base_e = 32'h5000;
        ecl_lsu_offset_e = 32'h4;
        ecl_lsu_wdata_e = 32'h000000BB;
        
        @(posedge clk);
        ecl_lsu_valid_e = 0;
        
        // Wait for the write request (from the STB, one cycle after LS2)
        wait_wr_req();
        
        $display("  Generated Address (LS2): 0x%h", lsu_biu_wr_addr_ls2);
        $display("  Address[2:0] = 3'b%b (Position 4)", lsu_biu_wr_addr_ls2[2:0]);
        $display("  This is the first byte of upper 32-bit region");
        
        expected_strb = 8'b00010000;
        
        $display("  Expected wstrb: 0b%b", expected_strb);
        $display("  Actual wstrb:   0b%b", lsu_biu_wr_strb_ls2);
        
        if (lsu_biu_wr_strb_ls2 !== expected_strb) begin
            $display("  ERROR: WSTRB mismatch!");
            local_error = 1;
        end
        
        print_byte_analysis(lsu_biu_wr_strb_ls2, lsu_biu_wr_data_ls2);
        send_biu_response_with_wr_fin();
        
        // Display test result with detailed info
        if (local_error == 0 && wr_fin_check_error == 0) begin
            $display("  [Test %0d] PASS - Addr: 0x%h, Data: 0x%h, WSTRB: 0b%b", 
                     test_count, lsu_biu_wr_addr_ls2, 
                     lsu_biu_wr_data_ls2[39:32], lsu_biu_wr_strb_ls2);
            test_passed = test_passed + 1;
        end else begin
            $display("  [Test %0d] FAIL", test_count);
            test_failed = test_failed + 1;
        end
    end
endtask

task test_high_address;
    reg [31:0] test_addr;
    integer local_error;
    
    begin
        local_error = 0;
        test_count = test_count + 1;
        test_addr = 32'hFFFF_FFFC;
        
        $display("\n[Test %0d] Store Word at High Address 0x%h", 
                 test_count, test_addr);
        
        @(posedge clk);
        ecl_lsu_valid_e = 1;
        ecl_lsu_op_e = `LLSU_ST_W;
        ecl_lsu_base_e = 32'hFFFF_FFFC;
        ecl_lsu_offset_e = 32'h0;
        ecl_lsu_wdata_e = 32'hDEADBEEF;
        
        @(posedge clk);
        ecl_lsu_valid_e = 0;
        
        // Wait for the write request (from the STB, one cycle after LS2)
        wait_wr_req();
        
        $display("  Generated Address (LS2): 0x%h", lsu_biu_wr_addr_ls2);
        $display("  Address[2:0] = 3'b%b (Position 0-3)", lsu_biu_wr_addr_ls2[2:0]);
        $display("  Testing near maximum 32-bit address");
        
        expected_strb = 8'b11110000;
        
        $display("  Expected wstrb: 0b%b", expected_strb);
        $display("  Actual wstrb:   0b%b", lsu_biu_wr_strb_ls2);
        
        if (lsu_biu_wr_strb_ls2 !== expected_strb) begin
            $display("  ERROR: WSTRB mismatch!");
            local_error = 1;
        end
        
        print_byte_analysis(lsu_biu_wr_strb_ls2, lsu_biu_wr_data_ls2);
        send_biu_response_with_wr_fin();
        
        // Display test result with detailed info
        if (local_error == 0 && wr_fin_check_error == 0) begin
            $display("  [Test %0d] PASS - Addr: 0x%h, Data: 0x%h, WSTRB: 0b%b", 
                     test_count, lsu_biu_wr_addr_ls2, 
                     lsu_biu_wr_data_ls2[63:32], lsu_biu_wr_strb_ls2);
            test_passed = test_passed + 1;
        end else begin
            $display("  [Test %0d] FAIL", test_count);
            test_failed = test_failed + 1;
        end
    end
endtask

// ========================================
// Special Test for WR_FIN signal
// ========================================

task test_wr_fin_signal;
    integer local_error;
    integer seen;
    
    begin
        local_error = 0;
        test_count = test_count + 1;
        
        $display("\n[Test %0d] Testing WR_FIN signal propagation", test_count);
        $display("  Testing lsu_ecl_wr_fin_ls3 after the B response (biu_lsu_wr_fin_ls3)");
        
        // Simple store operation to trigger wr_fin
        @(posedge clk);
        ecl_lsu_valid_e = 1;
        ecl_lsu_op_e = `LLSU_ST_B;
        ecl_lsu_base_e = 32'h6000;
        ecl_lsu_offset_e = 32'h0;
        ecl_lsu_wdata_e = 32'h000000FF;
        
        @(posedge clk);
        ecl_lsu_valid_e = 0;
        
        // Wait for the write request (from the STB, one cycle after LS2)
        wait_wr_req();
        
        // No finish before the B response
        if (lsu_ecl_wr_fin_ls3 !== 1'b0) begin
            $display("  ERROR: lsu_ecl_wr_fin_ls3 should be 0 before biu_lsu_wr_fin_ls3");
            local_error = 1;
        end

        // Ack, B response, then exactly one lsu_ecl_wr_fin_ls3
        send_wr_ack_and_fin(0, seen);
        if (seen != 1)
            local_error = 1;

        if (local_error == 0) begin
            $display("  [Test %0d] PASS - WR_FIN signal correctly propagated", test_count);
            test_passed = test_passed + 1;
        end else begin
            $display("  [Test %0d] FAIL", test_count);
            test_failed = test_failed + 1;
        end
    end
endtask

// ========================================
// Helper Tasks
// ========================================

function integer verify_wstrb_and_check_data;
    input [7:0]  test_data;
    input integer position;
    
    integer local_error;
    begin
        local_error = 0;
        
        $display("  Expected wstrb: 0b%b (0x%h)", expected_strb, expected_strb);
        $display("  Actual wstrb:   0b%b (0x%h)", lsu_biu_wr_strb_ls2, lsu_biu_wr_strb_ls2);
        
        if (lsu_biu_wr_strb_ls2 !== expected_strb) begin
            $display("  ERROR: WSTRB mismatch!");
            local_error = 1;
        end else begin
            $display("  WSTRB correct!");
        end
        
        // Check data at the specific position
        case (position)
            0: if (lsu_biu_wr_data_ls2[7:0] !== test_data) begin
                $display("  ERROR: Data at position 0 incorrect!");
                local_error = 1;
            end
            1: if (lsu_biu_wr_data_ls2[15:8] !== test_data) begin
                $display("  ERROR: Data at position 1 incorrect!");
                local_error = 1;
            end
            2: if (lsu_biu_wr_data_ls2[23:16] !== test_data) begin
                $display("  ERROR: Data at position 2 incorrect!");
                local_error = 1;
            end
            3: if (lsu_biu_wr_data_ls2[31:24] !== test_data) begin
                $display("  ERROR: Data at position 3 incorrect!");
                local_error = 1;
            end
            4: if (lsu_biu_wr_data_ls2[39:32] !== test_data) begin
                $display("  ERROR: Data at position 4 incorrect!");
                local_error = 1;
            end
            5: if (lsu_biu_wr_data_ls2[47:40] !== test_data) begin
                $display("  ERROR: Data at position 5 incorrect!");
                local_error = 1;
            end
            6: if (lsu_biu_wr_data_ls2[55:48] !== test_data) begin
                $display("  ERROR: Data at position 6 incorrect!");
                local_error = 1;
            end
            7: if (lsu_biu_wr_data_ls2[63:56] !== test_data) begin
                $display("  ERROR: Data at position 7 incorrect!");
                local_error = 1;
            end
        endcase
        
        verify_wstrb_and_check_data = local_error;
    end
endfunction

task send_biu_response_with_wr_fin;
    integer seen;
    begin
        send_wr_ack_and_fin(1, seen);
    end
endtask

// Wait (up to 20 cycles) until the LSU requests the write. Returns at a
// negedge with lsu_biu_wr_req_ls2 high, so the write port can be checked.
task wait_wr_req;
    integer n;
    begin
        n = 0;
        @(negedge clk);
        while (lsu_biu_wr_req_ls2 !== 1'b1 && n < 20) begin
            @(negedge clk);
            n = n + 1;
        end
        if (lsu_biu_wr_req_ls2 !== 1'b1) begin
            $display("  [WR_REQ ERROR] no lsu_biu_wr_req_ls2 within 20 cycles");
            wr_fin_check_error = wr_fin_check_error + 1;
        end
    end
endtask

// Ack the pending write as the BIU does (while the request is up), send a
// one-cycle B response (biu_lsu_wr_fin_ls3) two cycles later and count the
// cycles with lsu_ecl_wr_fin_ls3 in the B cycle and the 3 after it. A
// strongly-ordered store ends when the STB is empty, one cycle after B.
// Returns the count, which has to be 1.
task send_wr_ack_and_fin;
    input   verbose;
    output  integer seen;
    integer n;
    begin
        @(negedge clk);
        biu_lsu_wr_ack_ls2 = lsu_biu_wr_req_ls2;
        @(negedge clk);
        biu_lsu_wr_ack_ls2 = 0;

        repeat(2) @(negedge clk);
        biu_lsu_wr_fin_ls3 = 1;
        wr_fin_monitor_count = wr_fin_monitor_count + 1;
        if (verbose)
            $display("  [WR_FIN] biu_lsu_wr_fin_ls3 asserted at time %0t", $time);

        seen = 0;
        for (n = 0; n < 4; n = n + 1) begin
            #1;
            if (lsu_ecl_wr_fin_ls3 === 1'b1)
                seen = seen + 1;
            @(negedge clk);
            biu_lsu_wr_fin_ls3 = 0;
        end

        if (seen == 1) begin
            if (verbose)
                $display("  [WR_FIN OK] lsu_ecl_wr_fin_ls3 asserted for one cycle after the B response");
        end else begin
            $display("  [WR_FIN ERROR] lsu_ecl_wr_fin_ls3 high for %0d cycle(s) after the B response, expected 1", seen);
            wr_fin_check_error = wr_fin_check_error + 1;
        end
    end
endtask


task verify_wstrb_data_combination;
    input [7:0] wstrb;
    input [63:0] data;
    
    reg [63:0] combined_result;
    integer j;
    
    begin
        $display("  Verifying wstrb-data combination:");
        
        // Simulate what BIU does: for each byte, if wstrb=1, use data; if wstrb=0, ignore
        combined_result = 64'h0;
        for (j = 0; j < 8; j = j + 1) begin
            if (wstrb[j]) begin
                combined_result[j*8+:8] = data[j*8+:8];
            end
        end
        
        $display("    Combined result (wstrb ORed with data): 0x%h", combined_result);
        $display("    Note: BIU will write only bytes where wstrb=1");
    end
endtask

task print_byte_analysis;
    input [7:0] wstrb;
    input [63:0] data;
    
    integer k;
    
    begin
        $display("  Byte-by-byte analysis:");
        for (k = 0; k < 8; k = k + 1) begin
            $display("    Byte %0d: wstrb=%b, data=0x%h, %s", 
                     k, wstrb[k], data[k*8+:8],
                     wstrb[k] ? "ENABLED (will be written)" : "DISABLED (ignored)");
        end
    end
endtask

// Monitor outputs
always @(posedge clk) begin
    // Monitor exception signals
    if (lsu_ecl_except_ale_e) begin
        $display("[%0t] ALE Exception at Address: 0x%h", $time, lsu_ecl_except_badv_ls1);
        ale_exception = 1;
    end
    
    if (lsu_ecl_except_buserr_ls3) begin
        $display("[%0t] Bus Error Exception", $time);
    end
    
    if (lsu_ecl_except_ecc_ls3) begin
        $display("[%0t] ECC Error Exception", $time);
    end
    
    // Monitor load data return (if any)
    if (lsu_ecl_data_valid_ls3) begin
        $display("[%0t] Load Data Return: data=0x%h", $time, lsu_ecl_data_ls3);
    end
    
    
    // Optional monitor for LL/SC signals
    if (lsu_ecl_sc_fin_e) begin
        $display("[%0t] SC instruction finished at LS1", $time);
    end
    if (lsu_csr_llb_set_e) begin
        $display("[%0t] LLbit set by ll.w", $time);
    end
    if (lsu_csr_llb_clr_e) begin
        $display("[%0t] LLbit cleared by sc.w success", $time);
    end
end

endmodule
