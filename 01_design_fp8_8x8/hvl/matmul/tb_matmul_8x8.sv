`timescale 1ns/1ps

// -----------------------------------------------------------------------------
// tb_matmul_8x8: testbench for matmul_8x8_with_ram
// -----------------------------------------------------------------------------
//   +TEST=ones      A = B = all 1.0                -> C = all 8.0, no flags
//   +TEST=mixed     A, B pseudo-random in {+-0.75, +-1, +-1.5}
//                   (rounding -> inexact; partial sums below 0.25 are
//                   flushed to 0 -> underflow)
//   +TEST=overflow  A = B = all 2.0 -> 8 x 4.0 = 32 > 15.5 (max FP8)
//                   -> C = +inf, overflow flag expected
//
// FP8 = e3m4, bias 3: 1.0 = 8'h30, 2.0 = 8'h40, 8.0 = 8'h60, +inf = 8'h70
//
// Expected C and flags come from fp8_ref_pkg, a bit-exact model of fp8_mul /
// fp8_add (checked for all 65,536 inputs by tb_fp8_ref_check). Each C[i][j] is
// accumulated in the same order as the hardware MAC:
//   acc = +0;  for k = 0..7:  acc = fp8_add(fp8_mul(A[i][k], B[k][j]), acc)
//   then one more acc = fp8_add(+0, acc) for the zero padding after the data
//   (only changes a -0 result to +0)
//
// Memory layout (see matmul_8x8_with_ram.sv), LSB = lowest row/column index:
//   u_matrix_A0.ram[k] = {A[3][k], A[2][k], A[1][k], A[0][k]}   column k, rows 0-3
//   u_matrix_A1.ram[k] = {A[7][k], ..., A[4][k]}                column k, rows 4-7
//   u_matrix_B0.ram[k] = {B[k][3], ..., B[k][0]}                row k, cols 0-3
//   u_matrix_B1.ram[k] = {B[k][7], ..., B[k][4]}                row k, cols 4-7
//   u_matrix_C0.ram[j] = {C[3][j], ..., C[0][j]}                column j, rows 0-3
//   u_matrix_C1.ram[j] = {C[7][j], ..., C[4][j]}                column j, rows 4-7
// -----------------------------------------------------------------------------

module tb_matmul_8x8;

    import fp8_ref_pkg::*;

    // -------------------------------------------------------------------------
    // DUT signals
    // -------------------------------------------------------------------------

    logic       clk;
    logic       resetn;
    logic       pe_resetn;
    logic       start;
    logic       done;
    logic [3:0] flags;

    // -------------------------------------------------------------------------
    // DUT (external memory ports unused: the memories are loaded hierarchically)
    // -------------------------------------------------------------------------

    matmul_8x8_with_ram u_matmul (
        .clk              (clk),
        .resetn           (resetn),
        .pe_resetn        (pe_resetn),
        .address_mat_a    (10'd0),
        .address_mat_b    (10'd0),
        .address_mat_c    (10'd0),
        .address_stride_a (8'd1),
        .address_stride_b (8'd1),
        .address_stride_c (8'd1),
        .bram_addr_a_ext  ('0),
        .bram_rdata_a_ext (),
        .bram_wdata_a_ext ('0),
        .bram_we_a_ext    ('0),
        .bram_addr_b_ext  ('0),
        .bram_rdata_b_ext (),
        .bram_wdata_b_ext ('0),
        .bram_we_b_ext    ('0),
        .bram_addr_c_ext  ('0),
        .bram_rdata_c_ext (),
        .bram_wdata_c_ext ('0),
        .bram_we_c_ext    ('0),
        .start            (start),
        .done             (done),
        .flags            (flags)
    );

    // -------------------------------------------------------------------------
    // Test data
    // -------------------------------------------------------------------------

    logic [7:0] A     [8][8];
    logic [7:0] B     [8][8];
    logic [7:0] C_exp [8][8];
    logic [7:0] C_got [8][8];
    logic [3:0] flags_exp;      // OR of the flags of every modelled MUL / ADD
    string      test;
    int         errors;

    // -------------------------------------------------------------------------
    // Clock: 20 ns period (same as the baseline)
    // -------------------------------------------------------------------------

    initial begin
        clk = 1'b0;
        forever #10 clk = ~clk;
    end

    // -------------------------------------------------------------------------
    // Build the test matrices
    // -------------------------------------------------------------------------

    task automatic make_matrices();
        // pool: 0.75, 1, 1.5, -0.75, -1, -1.5
        logic [7:0] pool [0:5];
        int         seed;

        pool[0] = 8'h28;
        pool[1] = 8'h30;
        pool[2] = 8'h38;
        pool[3] = 8'hA8;
        pool[4] = 8'hB0;
        pool[5] = 8'hB8;
        seed    = 2026;

        for (int i = 0; i < 8; i++) begin
            for (int j = 0; j < 8; j++) begin
                if (test == "ones") begin                   // 1.0
                    A[i][j] = 8'h30;
                    B[i][j] = 8'h30;
                end
                else if (test == "overflow") begin          // 2.0
                    A[i][j] = 8'h40;
                    B[i][j] = 8'h40;
                end
                else begin                                  // mixed
                    A[i][j] = pool[$urandom(seed) % 6];
                    seed++;
                    B[i][j] = pool[$urandom(seed) % 6];
                    seed++;
                end
            end
        end
    endtask

    // -------------------------------------------------------------------------
    // Reference model
    // -------------------------------------------------------------------------

    task automatic compute_expected();
        fp8_res_t   m, s;
        logic [7:0] acc;

        flags_exp = 4'b0;
        for (int i = 0; i < 8; i++) begin
            for (int j = 0; j < 8; j++) begin
                acc = 8'h00;
                for (int k = 0; k < 8; k++) begin
                    m         = fp8_mul_ref(A[i][k], B[k][j]);
                    s         = fp8_add_ref(m.value, acc);
                    acc       = s.value;
                    flags_exp = flags_exp | m.flags | s.flags;
                end
                // After the last product the PE keeps adding +0 (the zero
                // padding behind the data) until C is latched. That changes
                // nothing except -0, which becomes +0 (-0 + +0 = +0).
                s           = fp8_add_ref(8'h00, acc);
                acc         = s.value;
                C_exp[i][j] = acc;
            end
        end
    endtask

    // -------------------------------------------------------------------------
    // Load the input memories
    // -------------------------------------------------------------------------

    task automatic load_memories();
        for (int k = 0; k < 8; k++) begin
            u_matmul.u_matrix_A0.ram[k] = {A[3][k], A[2][k], A[1][k], A[0][k]};
            u_matmul.u_matrix_A1.ram[k] = {A[7][k], A[6][k], A[5][k], A[4][k]};
            u_matmul.u_matrix_B0.ram[k] = {B[k][3], B[k][2], B[k][1], B[k][0]};
            u_matmul.u_matrix_B1.ram[k] = {B[k][7], B[k][6], B[k][5], B[k][4]};
        end
    endtask

    // -------------------------------------------------------------------------
    // Print a matrix as real numbers (which: 0 = A, 1 = B, 2 = C from the RAMs)
    // -------------------------------------------------------------------------

    task automatic print_matrix(input string name, input int which);
        logic [7:0] x;

        $display("  %s", name);
        for (int i = 0; i < 8; i++) begin
            $write("   ");
            for (int j = 0; j < 8; j++) begin
                x = (which == 0) ? A[i][j] : (which == 1) ? B[i][j] : C_got[i][j];
                if (x[6:0] == 7'h70) begin
                    $write("   %sinf", x[7] ? "-" : "+");
                end
                else if (x[6:4] == 3'b111) begin
                    $write("    nan");
                end
                else begin
                    $write(" %6.2f", fp8_to_real(x));
                end
            end
            $write("\n");
        end
    endtask

    // -------------------------------------------------------------------------
    // Read back and check C
    // -------------------------------------------------------------------------

    task automatic check_result();
        logic [31:0] w0, w1;

        errors = 0;
        for (int j = 0; j < 8; j++) begin
            w0 = u_matmul.u_matrix_C0.ram[j];
            w1 = u_matmul.u_matrix_C1.ram[j];
            for (int r = 0; r < 4; r++) begin
                C_got[r][j]   = w0[8*r +: 8];
                C_got[r+4][j] = w1[8*r +: 8];
            end
        end

        print_matrix("A", 0);
        print_matrix("B", 1);

        $display("  C expected (hex)              C from RAM C0/C1 (hex)");
        for (int i = 0; i < 8; i++) begin
            $write("   ");
            for (int j = 0; j < 8; j++) begin
                $write("%2h ", C_exp[i][j]);
            end
            $write("   ");
            for (int j = 0; j < 8; j++) begin
                $write("%2h ", C_got[i][j]);
                if (C_got[i][j] !== C_exp[i][j]) begin
                    errors++;
                end
            end
            $write("\n");
        end
        print_matrix("C (real)", 2);

        // flags is sticky in the DUT, so it can be read directly
        $display("  flags {ovf,unf,inv,inx}: expected %b, DUT %b", flags_exp, flags);
        if (flags !== flags_exp) begin
            errors++;
        end

        if (errors == 0) begin
            $display("TEST PASS (%s): all 64 elements of C and the flags correct", test);
        end
        else begin
            $fatal(1, "TEST FAIL (%s): %0d mismatches", test, errors);
        end
    endtask

    // -------------------------------------------------------------------------
    // Main sequence
    // -------------------------------------------------------------------------

    initial begin
        if (!$value$plusargs("TEST=%s", test)) begin
            test = "ones";
        end

        make_matrices();
        compute_expected();
        load_memories();

        resetn    = 1'b0;
        pe_resetn = 1'b0;
        start     = 1'b0;
        #55;
        resetn    = 1'b1;
        pe_resetn = 1'b1;
        #60;
        start     = 1'b1;

        fork
            begin
                @(posedge done);
                start = 1'b0;
            end
            begin
                #5000;
                $fatal(1, "TEST FAIL (%s): timeout, done never asserted", test);
            end
        join_any
        disable fork;

        #100;   // let the last writes land
        check_result();
        $finish;
    end

    // -------------------------------------------------------------------------
    // Waveform: FSDB with +define+FSDB (VCS + Verdi), VCD with +define+VCD
    // (Verilator + Surfer). +NO_WAVE skips the dump; +WAVEFILE=<name> sets the
    // file (default matmul_8x8.fsdb / matmul_8x8.vcd).
    // -------------------------------------------------------------------------
    initial begin
        string wavefile;
        if (!$test$plusargs("NO_WAVE")) begin
`ifdef FSDB
            if (!$value$plusargs("WAVEFILE=%s", wavefile)) begin
                wavefile = "matmul_8x8.fsdb";
            end
            $fsdbDumpfile(wavefile);
            $fsdbDumpvars(0, tb_matmul_8x8);
            $fsdbDumpMDA(0, tb_matmul_8x8);   // also dump the RAM arrays
`elsif VCD
            if (!$value$plusargs("WAVEFILE=%s", wavefile)) begin
                wavefile = "matmul_8x8.vcd";
            end
            $dumpfile(wavefile);
            $dumpvars(0, tb_matmul_8x8);
`endif
        end
    end

endmodule
