// -----------------------------------------------------------------------------
// error_inject: error injection with force / release (ENV sva)
// -----------------------------------------------------------------------------
// Bound into the testbench top (bind at the bottom), so the ENV apb
// testbench file is not edited. Nothing happens unless a plusarg asks for it,
// so a normal run still passes:
//
//   +INJECT_TOP  job 4: force c_data_available = 0 for 3 cycles right when the
//                core starts writing C.
//                -> top-level A1, A3 and A4 fail (and the C check of job 4
//                   fails: c_data_available is the C RAM write enable, so
//                   those columns keep job 3's values)
//
//   +INJECT_PE   job 3: force u_pe11.out_a = 8'hAA for 2 cycles in the middle
//                of the computation.
//                -> PE assertion A1 (out_a == last in_a) fails in u_pe11, 3 times:
//                   2 forced cycles + 1 cycle after release (out_a is a flop,
//                   it keeps 8'hAA until the next clock edge)
//                   (and C is wrong, because u_pe12 receives the bad value)
//
// Paths are absolute from the testbench top module.
// -----------------------------------------------------------------------------

`define MM_CORE matmul_uvm_tb.u_dut.u_matmul_4x4
`define MM_PE11 `MM_CORE.u_systolic_pe_matrix.u_pe11

module error_inject;

    // Wait for the n-th START of the matmul core (one per job)
    task automatic wait_job_start(input int n);
        repeat (n) @(posedge `MM_CORE.start_mat_mul);
    endtask

    initial begin
        if ($test$plusargs("INJECT_TOP")) begin
            wait_job_start(4);
            repeat (15) @(posedge `MM_CORE.clk);
            @(negedge `MM_CORE.clk);
            $display("%0t INJECT_TOP: force c_data_available = 0 (job 4)", $time);
            force `MM_CORE.c_data_available = 1'b0;
            repeat (3) @(negedge `MM_CORE.clk);
            release `MM_CORE.c_data_available;
            $display("%0t INJECT_TOP: release c_data_available", $time);
        end
    end

    initial begin
        if ($test$plusargs("INJECT_PE")) begin
            wait_job_start(3);
            repeat (8) @(posedge `MM_CORE.clk);
            @(negedge `MM_CORE.clk);
            $display("%0t INJECT_PE: force u_pe11.out_a = 8'hAA (job 3)", $time);
            force `MM_PE11.out_a = 8'hAA;
            repeat (2) @(negedge `MM_CORE.clk);
            release `MM_PE11.out_a;
            $display("%0t INJECT_PE: release u_pe11.out_a", $time);
        end
    end

endmodule: error_inject

bind matmul_uvm_tb error_inject u_error_inject ();
