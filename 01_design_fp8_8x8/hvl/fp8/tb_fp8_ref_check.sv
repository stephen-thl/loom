`timescale 1ns/1ps

// -----------------------------------------------------------------------------
// tb_fp8_ref_check: SV reference model vs the RTL FP8 units
// -----------------------------------------------------------------------------
// Compares fp8_ref_pkg (fp8_mul_ref / fp8_add_ref) with fp8_mul / fp8_add for
// all 65,536 (a, b) pairs. tb_matmul_8x8 uses the same model for its expected
// results, so this check has to pass first. Prints TEST PASS / TEST FAIL.
// -----------------------------------------------------------------------------

module tb_fp8_ref_check;

    import fp8_ref_pkg::*;

    // -------------------------------------------------------------------------
    // DUT signals
    // -------------------------------------------------------------------------

    logic [7:0] a, b;
    logic [7:0] mul_result, add_result;
    logic [3:0] mul_flags, add_flags;

    fp8_res_t   mul_ref, add_ref;
    int         errors;

    // -------------------------------------------------------------------------
    // DUT
    // -------------------------------------------------------------------------

    fp8_mul u_mul (
        .a      (a),
        .b      (b),
        .result (mul_result),
        .flags  (mul_flags)
    );

    fp8_add u_add (
        .a      (a),
        .b      (b),
        .result (add_result),
        .flags  (add_flags)
    );

    // -------------------------------------------------------------------------
    // Main sequence
    // -------------------------------------------------------------------------

    initial begin
        errors = 0;

        for (int i = 0; i < 256; i++) begin
            for (int j = 0; j < 256; j++) begin
                a = 8'(i);
                b = 8'(j);
                #1;

                mul_ref = fp8_mul_ref(a, b);
                add_ref = fp8_add_ref(a, b);

                if ({mul_result, mul_flags} !== {mul_ref.value, mul_ref.flags}) begin
                    if (errors < 5) begin
                        $display("MUL %h*%h rtl=%h/%b ref=%h/%b",
                                 a, b, mul_result, mul_flags, mul_ref.value, mul_ref.flags);
                    end
                    errors++;
                end

                if ({add_result, add_flags} !== {add_ref.value, add_ref.flags}) begin
                    if (errors < 5) begin
                        $display("ADD %h+%h rtl=%h/%b ref=%h/%b",
                                 a, b, add_result, add_flags, add_ref.value, add_ref.flags);
                    end
                    errors++;
                end
            end
        end

        if (errors == 0) begin
            $display("TEST PASS (ref_check): model matches fp8_mul and fp8_add for all 65536 pairs");
        end
        else begin
            $fatal(1, "TEST FAIL (ref_check): %0d mismatches", errors);
        end
        $finish;
    end

    // -------------------------------------------------------------------------
    // Waveform: FSDB with +define+FSDB (VCS + Verdi), VCD with +define+VCD
    // (Verilator + Surfer). +NO_WAVE skips the dump; +WAVEFILE=<name> sets the
    // file (default ref_check.fsdb / ref_check.vcd).
    // -------------------------------------------------------------------------
    initial begin
        string wavefile;
        if (!$test$plusargs("NO_WAVE")) begin
`ifdef FSDB
            if (!$value$plusargs("WAVEFILE=%s", wavefile)) begin
                wavefile = "ref_check.fsdb";
            end
            $fsdbDumpfile(wavefile);
            $fsdbDumpvars(0, tb_fp8_ref_check);
`elsif VCD
            if (!$value$plusargs("WAVEFILE=%s", wavefile)) begin
                wavefile = "ref_check.vcd";
            end
            $dumpfile(wavefile);
            $dumpvars(0, tb_fp8_ref_check);
`endif
        end
    end

endmodule
