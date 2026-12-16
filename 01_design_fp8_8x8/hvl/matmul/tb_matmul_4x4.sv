`timescale 1ns/1ps

`include "matmul_defs.svh"

// -----------------------------------------------------------------------------
// tb_matmul_4x4: directed tests for matmul_4x4_with_ram
// -----------------------------------------------------------------------------
// Loads A and B through the external RAM ports, runs one job per test and
// reads C back through the same ports. Each test checks C and the sticky
// flags {overflow, underflow, invalid, inexact}:
//   Test 1  basic       exact products, no flags
//   Test 2  overflow    result above 15.5 -> +inf, overflow
//   Test 3  underflow   result below 0.25 -> 0, underflow
//   Test 4  invalid     inf x 0 -> NaN, invalid
//   Test 5  inexact     result needs rounding, inexact
//
// FP8 e3m4, bias 3: 1.0 = 8'h30, 2.0 = 8'h40, +inf = 8'h70
// -----------------------------------------------------------------------------

module tb_matmul_4x4;

    // -------------------------------------------------------------------------
    // Parameters
    // -------------------------------------------------------------------------

    localparam time CLK_PERIOD = 20ns;

    // -------------------------------------------------------------------------
    // DUT signals
    // -------------------------------------------------------------------------

    logic clk;
    logic resetn;
    logic pe_resetn;
    logic start;
    logic done;

    logic [3:0] flags;

    logic [`AWIDTH-1:0]               bram_addr_a_ext;
    logic [`MAT_MUL_SIZE*`DWIDTH-1:0] bram_rdata_a_ext;
    logic [`MAT_MUL_SIZE*`DWIDTH-1:0] bram_wdata_a_ext;
    logic [`MASK_WIDTH-1:0]           bram_we_a_ext;

    logic [`AWIDTH-1:0]               bram_addr_b_ext;
    logic [`MAT_MUL_SIZE*`DWIDTH-1:0] bram_rdata_b_ext;
    logic [`MAT_MUL_SIZE*`DWIDTH-1:0] bram_wdata_b_ext;
    logic [`MASK_WIDTH-1:0]           bram_we_b_ext;

    logic [`AWIDTH-1:0]               bram_addr_c_ext;
    logic [`MAT_MUL_SIZE*`DWIDTH-1:0] bram_rdata_c_ext;
    logic [`MAT_MUL_SIZE*`DWIDTH-1:0] bram_wdata_c_ext;
    logic [`MASK_WIDTH-1:0]           bram_we_c_ext;

    int unsigned pass_count;
    int unsigned fail_count;

    // -------------------------------------------------------------------------
    // DUT
    // -------------------------------------------------------------------------

    matmul_4x4_with_ram u_matmul (
        .clk              (clk),
        .resetn           (resetn),
        .pe_resetn        (pe_resetn),

        .address_mat_a    ('0),
        .address_mat_b    ('0),
        .address_mat_c    ('0),

        .address_stride_a (8'd1),
        .address_stride_b (8'd1),
        .address_stride_c (8'd1),

        .bram_addr_a_ext  (bram_addr_a_ext),
        .bram_rdata_a_ext (bram_rdata_a_ext),
        .bram_wdata_a_ext (bram_wdata_a_ext),
        .bram_we_a_ext    (bram_we_a_ext),

        .bram_addr_b_ext  (bram_addr_b_ext),
        .bram_rdata_b_ext (bram_rdata_b_ext),
        .bram_wdata_b_ext (bram_wdata_b_ext),
        .bram_we_b_ext    (bram_we_b_ext),

        .bram_addr_c_ext  (bram_addr_c_ext),
        .bram_rdata_c_ext (bram_rdata_c_ext),
        .bram_wdata_c_ext (bram_wdata_c_ext),
        .bram_we_c_ext    (bram_we_c_ext),

        .start            (start),
        .done             (done),
        .flags            (flags)
    );

    // -------------------------------------------------------------------------
    // Clock
    // -------------------------------------------------------------------------

    initial begin
        clk = 1'b0;

        forever begin
            #(CLK_PERIOD / 2) clk = ~clk;
        end
    end

    // -------------------------------------------------------------------------
    // Reset
    // -------------------------------------------------------------------------

    task automatic reset_dut;

        resetn    = 1'b0;
        pe_resetn = 1'b0;
        start     = 1'b0;

        bram_addr_a_ext  = '0;
        bram_wdata_a_ext = '0;
        bram_we_a_ext    = '0;

        bram_addr_b_ext  = '0;
        bram_wdata_b_ext = '0;
        bram_we_b_ext    = '0;

        bram_addr_c_ext  = '0;
        bram_wdata_c_ext = '0;
        bram_we_c_ext    = '0;

        repeat (3) @(posedge clk);

        @(negedge clk);
        resetn    = 1'b1;
        pe_resetn = 1'b1;

        repeat (2) @(posedge clk);

    endtask

    // -------------------------------------------------------------------------
    // Write Matrix A
    // -------------------------------------------------------------------------

    task automatic write_matrix_a(
        input logic [`AWIDTH-1:0]               addr,
        input logic [`MAT_MUL_SIZE*`DWIDTH-1:0] data
    );

        @(negedge clk);

        bram_addr_a_ext  = addr;
        bram_wdata_a_ext = data;
        bram_we_a_ext    = '1;

        @(negedge clk);

        bram_we_a_ext = '0;

    endtask

    // -------------------------------------------------------------------------
    // Write Matrix B
    // -------------------------------------------------------------------------

    task automatic write_matrix_b(
        input logic [`AWIDTH-1:0]               addr,
        input logic [`MAT_MUL_SIZE*`DWIDTH-1:0] data
    );

        @(negedge clk);

        bram_addr_b_ext  = addr;
        bram_wdata_b_ext = data;
        bram_we_b_ext    = '1;

        @(negedge clk);

        bram_we_b_ext = '0;

    endtask

    // -------------------------------------------------------------------------
    // Start Matrix Multiplication
    // -------------------------------------------------------------------------

    task automatic run_matmul;

        @(negedge clk);
        start = 1'b1;

        @(negedge clk);
        start = 1'b0;

        @(posedge done);

        // Allow the final RAM write to complete.
        @(posedge clk);

    endtask

    // -------------------------------------------------------------------------
    // Check Matrix C
    // -------------------------------------------------------------------------

    task automatic check_matrix_c(
        input logic [`AWIDTH-1:0]               addr,
        input logic [`MAT_MUL_SIZE*`DWIDTH-1:0] expected
    );

        @(negedge clk);
        bram_addr_c_ext = addr;

        @(posedge clk);
        #1;

        if (bram_rdata_c_ext === expected) begin
            $display("PASS: C[%0d] = %h",
                addr,
                bram_rdata_c_ext
            );

            pass_count++;
        end
        else begin
            $error(
                "FAIL: C[%0d] expected %h, got %h",
                addr,
                expected,
                bram_rdata_c_ext
            );

            fail_count++;
        end

    endtask

    // -------------------------------------------------------------------------
    // Check Flags
    // -------------------------------------------------------------------------

    task automatic check_flags(
        input logic [3:0] expected
    );

        // flags is sticky in the DUT (matmul_4x4_with_ram.sv), valid after done
        if (flags === expected) begin
            $display(
                "PASS: flags = %b",
                flags
            );

            pass_count++;
        end
        else begin
            $error(
                "FAIL: flags expected %b, got %b",
                expected,
                flags
            );

            fail_count++;
        end

    endtask

    // -------------------------------------------------------------------------
    // Test 1: Basic
    // -------------------------------------------------------------------------

    task automatic test_basic;

        $display("");
        $display("========================================");
        $display("TEST 1: BASIC");
        $display("========================================");

        reset_dut();

        // A = all 1.0
        write_matrix_a(10'd0, 32'h30303030);
        write_matrix_a(10'd1, 32'h30303030);
        write_matrix_a(10'd2, 32'h30303030);
        write_matrix_a(10'd3, 32'h30303030);

        // B = all 1.0
        write_matrix_b(10'd0, 32'h30303030);
        write_matrix_b(10'd1, 32'h30303030);
        write_matrix_b(10'd2, 32'h30303030);
        write_matrix_b(10'd3, 32'h30303030);

        run_matmul();

        // C = all 4.0
        check_matrix_c(10'd0, 32'h50505050);
        check_matrix_c(10'd1, 32'h50505050);
        check_matrix_c(10'd2, 32'h50505050);
        check_matrix_c(10'd3, 32'h50505050);

        check_flags(4'b0000);

    endtask

    // -------------------------------------------------------------------------
    // Test 2: Overflow
    // -------------------------------------------------------------------------

    task automatic test_overflow;

        $display("");
        $display("========================================");
        $display("TEST 2: OVERFLOW");
        $display("========================================");

        reset_dut();

        // A = 8.0 * I
        write_matrix_a(10'd0, 32'h00000060);
        write_matrix_a(10'd1, 32'h00006000);
        write_matrix_a(10'd2, 32'h00600000);
        write_matrix_a(10'd3, 32'h60000000);

        // B = 8.0 * I
        write_matrix_b(10'd0, 32'h00000060);
        write_matrix_b(10'd1, 32'h00006000);
        write_matrix_b(10'd2, 32'h00600000);
        write_matrix_b(10'd3, 32'h60000000);

        run_matmul();

        // 8.0 * 8.0 = 64 -> +Inf
        check_matrix_c(10'd0, 32'h00000070);
        check_matrix_c(10'd1, 32'h00007000);
        check_matrix_c(10'd2, 32'h00700000);
        check_matrix_c(10'd3, 32'h70000000);

        check_flags(4'b1001);

    endtask

    // -------------------------------------------------------------------------
    // Test 3: Underflow
    // -------------------------------------------------------------------------

    task automatic test_underflow;

        $display("");
        $display("========================================");
        $display("TEST 3: UNDERFLOW");
        $display("========================================");

        reset_dut();

        // A = 0.25 * I
        write_matrix_a(10'd0, 32'h00000010);
        write_matrix_a(10'd1, 32'h00001000);
        write_matrix_a(10'd2, 32'h00100000);
        write_matrix_a(10'd3, 32'h10000000);

        // B = 0.25 * I
        write_matrix_b(10'd0, 32'h00000010);
        write_matrix_b(10'd1, 32'h00001000);
        write_matrix_b(10'd2, 32'h00100000);
        write_matrix_b(10'd3, 32'h10000000);

        run_matmul();

        // 0.25 * 0.25 = 0.0625
        // Below minimum normal -> flushed to zero.
        check_matrix_c(10'd0, 32'h00000000);
        check_matrix_c(10'd1, 32'h00000000);
        check_matrix_c(10'd2, 32'h00000000);
        check_matrix_c(10'd3, 32'h00000000);

        check_flags(4'b0101);

    endtask

    // -------------------------------------------------------------------------
    // Test 4: Invalid
    // -------------------------------------------------------------------------

    task automatic test_invalid;

        $display("");
        $display("========================================");
        $display("TEST 4: INVALID");
        $display("========================================");

        reset_dut();

        // A = +Inf * I (+Inf = 8'h70)
        write_matrix_a(10'd0, 32'h00000070);
        write_matrix_a(10'd1, 32'h00007000);
        write_matrix_a(10'd2, 32'h00700000);
        write_matrix_a(10'd3, 32'h70000000);

        // B = 0
        write_matrix_b(10'd0, 32'h00000000);
        write_matrix_b(10'd1, 32'h00000000);
        write_matrix_b(10'd2, 32'h00000000);
        write_matrix_b(10'd3, 32'h00000000);

        run_matmul();

        // Inf * 0 is invalid and produces NaN (8'h78).
        // Because every C[i][j] contains an Inf * 0 operation in this setup,
        // all outputs become NaN.
        check_matrix_c(10'd0, 32'h78787878);
        check_matrix_c(10'd1, 32'h78787878);
        check_matrix_c(10'd2, 32'h78787878);
        check_matrix_c(10'd3, 32'h78787878);

        // invalid = 1
        check_flags(4'b0010);

    endtask

    // -------------------------------------------------------------------------
    // Test 5: Inexact
    // -------------------------------------------------------------------------

    task automatic test_inexact;

        $display("");
        $display("========================================");
        $display("TEST 5: INEXACT");
        $display("========================================");

        reset_dut();

        // A = 1.0625 * I
        write_matrix_a(10'd0, 32'h00000031);
        write_matrix_a(10'd1, 32'h00003100);
        write_matrix_a(10'd2, 32'h00310000);
        write_matrix_a(10'd3, 32'h31000000);

        // B = 1.0625 * I
        write_matrix_b(10'd0, 32'h00000031);
        write_matrix_b(10'd1, 32'h00003100);
        write_matrix_b(10'd2, 32'h00310000);
        write_matrix_b(10'd3, 32'h31000000);

        run_matmul();

        // 1.0625 * 1.0625 = 1.12890625
        // RNE -> 1.125 = 8'h32

        check_matrix_c(10'd0, 32'h00000032);
        check_matrix_c(10'd1, 32'h00003200);
        check_matrix_c(10'd2, 32'h00320000);
        check_matrix_c(10'd3, 32'h32000000);

        check_flags(4'b0001);

    endtask

    // -------------------------------------------------------------------------
    // Main test sequence
    // -------------------------------------------------------------------------

    initial begin

        pass_count = 0;
        fail_count = 0;

        test_basic();
        test_overflow();
        test_underflow();
        test_invalid();
        test_inexact();

        $display("");
        $display("========================================");
        $display("TEST SUMMARY");
        $display("========================================");
        $display("PASS = %0d", pass_count);
        $display("FAIL = %0d", fail_count);
        $display("========================================");

        if (fail_count == 0) begin
            $display("TEST PASS (all): %0d checks", pass_count);
        end
        else begin
            $fatal(1, "TEST FAIL (all): %0d of %0d checks failed",
                   fail_count, pass_count + fail_count);
        end

        $finish;

    end

    // -------------------------------------------------------------------------
    // Waveform: FSDB with +define+FSDB (VCS + Verdi), VCD with +define+VCD
    // (Verilator + Surfer). +NO_WAVE skips the dump; +WAVEFILE=<name> sets the
    // file (default matmul_4x4.fsdb / matmul_4x4.vcd).
    // -------------------------------------------------------------------------
    initial begin
        string wavefile;
        if (!$test$plusargs("NO_WAVE")) begin
`ifdef FSDB
            if (!$value$plusargs("WAVEFILE=%s", wavefile)) begin
                wavefile = "matmul_4x4.fsdb";
            end
            $fsdbDumpfile(wavefile);
            $fsdbDumpvars(0, "+mda");
`elsif VCD
            if (!$value$plusargs("WAVEFILE=%s", wavefile)) begin
                wavefile = "matmul_4x4.vcd";
            end
            $dumpfile(wavefile);
            $dumpvars(0, tb_matmul_4x4);
`endif
        end
    end

endmodule
