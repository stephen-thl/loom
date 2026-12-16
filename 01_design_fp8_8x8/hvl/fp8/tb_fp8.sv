`timescale 1ns/1ps

// -----------------------------------------------------------------------------
// tb_fp8: testbench for fp8_mul and fp8_add
// -----------------------------------------------------------------------------
// Expected results come from fp8_model.py (fp8_mul_vectors.hex,
// fp8_add_vectors.hex).
//   +TEST=exhaustive  all 65,536 input pairs per unit, mismatch summary
//   +TEST=named       7 cases per unit, 10 ns apart, for the waveforms
//   +FSDB=<name>      waveform file for the named test (default fp8_named.fsdb)
// -----------------------------------------------------------------------------

module tb_fp8;

    // -------------------------------------------------------------------------
    // Reference vectors
    // -------------------------------------------------------------------------

    // Vector line: {a[7:0], b[7:0], result[7:0], flags[3:0]}, index = a*256 + b
    logic [27:0] mul_vec [0:65535];
    logic [27:0] add_vec [0:65535];

    // -------------------------------------------------------------------------
    // DUT signals
    // -------------------------------------------------------------------------

    logic [7:0] mul_a, mul_b, mul_result;
    logic [3:0] mul_flags;
    logic [7:0] add_a, add_b, add_result;
    logic [3:0] add_flags;

    // -------------------------------------------------------------------------
    // DUT
    // -------------------------------------------------------------------------

    fp8_mul u_mul (
        .a      (mul_a),
        .b      (mul_b),
        .result (mul_result),
        .flags  (mul_flags)
    );

    fp8_add u_add (
        .a      (add_a),
        .b      (add_b),
        .result (add_result),
        .flags  (add_flags)
    );

    // -------------------------------------------------------------------------
    // Scoreboard counters
    // -------------------------------------------------------------------------

    int mul_errors  = 0;
    int add_errors  = 0;
    int mul_checked = 0;
    int add_checked = 0;

    // -------------------------------------------------------------------------
    // Named cases: inputs and a description for the log
    // -------------------------------------------------------------------------

    task automatic mul_case(input int i, output logic [7:0] a, output logic [7:0] b, output string desc);
        case (i)
            0: begin a = 8'h40; b = 8'h48; desc = "2 x 3 = 6"; end
            1: begin a = 8'h31; b = 8'h31; desc = "1.0625 x 1.0625 = 1.1289 -> 1.125 (inexact)"; end
            2: begin a = 8'h00; b = 8'h50; desc = "0 x 5 = 0"; end
            3: begin a = 8'h6F; b = 8'h6F; desc = "15.5 x 15.5 -> inf (overflow)"; end
            4: begin a = 8'h10; b = 8'h10; desc = "0.25 x 0.25 = 0.0625 -> 0 (underflow)"; end
            5: begin a = 8'h70; b = 8'h00; desc = "inf x 0 -> NaN (invalid)"; end
            default: begin a = 8'h33; b = 8'h33; desc = "1.1875 x 1.1875 = 1.4102 -> 1.4375 (round up)"; end
        endcase
    endtask

    task automatic add_case(input int i, output logic [7:0] a, output logic [7:0] b, output string desc);
        case (i)
            0: begin a = 8'h30; b = 8'h40; desc = "1 + 2 = 3"; end
            1: begin a = 8'h48; b = 8'hB0; desc = "3 + (-1) = 2"; end
            2: begin a = 8'h30; b = 8'hB0; desc = "1 + (-1) = +0"; end
            3: begin a = 8'h60; b = 8'h10; desc = "8 + 0.25 = 8.25 -> 8 (inexact)"; end
            4: begin a = 8'h6F; b = 8'h6F; desc = "15.5 + 15.5 -> inf (overflow)"; end
            5: begin a = 8'h70; b = 8'hF0; desc = "inf + (-inf) -> NaN (invalid)"; end
            default: begin a = 8'h60; b = 8'h28; desc = "8 + 0.75 = 8.75 -> 9 (tie, round up to even)"; end
        endcase
    endtask

    // -------------------------------------------------------------------------
    // Check one input pair against the vectors
    // -------------------------------------------------------------------------

    task automatic check_mul(input logic [7:0] a, input logic [7:0] b, input bit show, input string desc);
        logic [11:0] expected;
        mul_a = a;
        mul_b = b;
        #1;
        expected = mul_vec[{a, b}][11:0];
        mul_checked++;
        if ({mul_result, mul_flags} !== expected) begin
            mul_errors++;
            if (mul_errors <= 10) begin
                $display("MUL MISMATCH a=%h b=%h got %h/%b expected %h/%b",
                         a, b, mul_result, mul_flags, expected[11:4], expected[3:0]);
            end
        end
        if (show) begin
            $display("%6t  mul  %h x %h = %h  flags %b  %-46s %s", $time, a, b,
                     mul_result, mul_flags, desc, ({mul_result, mul_flags} === expected) ? "PASS" : "FAIL");
        end
    endtask

    task automatic check_add(input logic [7:0] a, input logic [7:0] b, input bit show, input string desc);
        logic [11:0] expected;
        add_a = a;
        add_b = b;
        #1;
        expected = add_vec[{a, b}][11:0];
        add_checked++;
        if ({add_result, add_flags} !== expected) begin
            add_errors++;
            if (add_errors <= 10) begin
                $display("ADD MISMATCH a=%h b=%h got %h/%b expected %h/%b",
                         a, b, add_result, add_flags, expected[11:4], expected[3:0]);
            end
        end
        if (show) begin
            $display("%6t  add  %h + %h = %h  flags %b  %-46s %s", $time, a, b,
                     add_result, add_flags, desc, ({add_result, add_flags} === expected) ? "PASS" : "FAIL");
        end
    endtask

    // -------------------------------------------------------------------------
    // Main sequence
    // -------------------------------------------------------------------------

    initial begin
        string test;

        $timeformat(-9, 0, " ns", 6);
        $readmemh("../../hvl/fp8/fp8_mul_vectors.hex", mul_vec);
        $readmemh("../../hvl/fp8/fp8_add_vectors.hex", add_vec);
        mul_a = '0;
        mul_b = '0;
        add_a = '0;
        add_b = '0;

        if (!$value$plusargs("TEST=%s", test)) begin
            test = "exhaustive";
        end

        if (test == "named") begin
            #10;
            // Both units run side by side: case i on each at the same time
            for (int i = 0; i < 7; i++) begin
                logic [7:0] ma, mb, aa, ab;
                string md, ad;
                mul_case(i, ma, mb, md);
                add_case(i, aa, ab, ad);
                fork
                    check_mul(ma, mb, 1'b1, md);
                    check_add(aa, ab, 1'b1, ad);
                join
                #9;
            end
        end
        else begin
            for (int a = 0; a < 256; a++) begin
                for (int b = 0; b < 256; b++) begin
                    check_mul(8'(a), 8'(b), 1'b0, "");
                    check_add(8'(a), 8'(b), 1'b0, "");
                end
            end
        end

        $display("");
        $display("================ tb_fp8 summary (+TEST=%s) ================", test);
        $display("fp8_mul: %0d pairs checked, %0d mismatches", mul_checked, mul_errors);
        $display("fp8_add: %0d pairs checked, %0d mismatches", add_checked, add_errors);
        $display("============================================================");
        if (mul_errors == 0 && add_errors == 0) begin
            $display("TEST PASS (%s): fp8_mul and fp8_add match the reference vectors", test);
        end
        else begin
            $fatal(1, "TEST FAIL (%s): %0d mul + %0d add mismatches", test, mul_errors, add_errors);
        end
        $finish;
    end

    // -------------------------------------------------------------------------
    // Waveform: FSDB with +define+FSDB (VCS + Verdi), VCD with +define+VCD
    // (Verilator + Surfer). +NO_WAVE skips the dump; +WAVEFILE=<name> sets the
    // file (default fp8.fsdb / fp8.vcd).
    // -------------------------------------------------------------------------
    initial begin
        string wavefile;
        if (!$test$plusargs("NO_WAVE")) begin
`ifdef FSDB
            if (!$value$plusargs("WAVEFILE=%s", wavefile)) begin
                wavefile = "fp8.fsdb";
            end
            $fsdbDumpfile(wavefile);
            $fsdbDumpvars(0, tb_fp8);
`elsif VCD
            if (!$value$plusargs("WAVEFILE=%s", wavefile)) begin
                wavefile = "fp8.vcd";
            end
            $dumpfile(wavefile);
            $dumpvars(0, tb_fp8);
`endif
        end
    end

endmodule
