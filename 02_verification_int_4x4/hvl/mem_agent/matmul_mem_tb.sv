`timescale 1ns/1ps

// -----------------------------------------------------------------------------
// matmul_mem_tb: UVM testbench top for apb_matmul_4x4 (ENV mem)
// -----------------------------------------------------------------------------
// The RAM-less DUT with its four interfaces connected to UVM agents.
//   apb_vif : APB VIP interface (32-bit buses; the DUT uses PADDR[7:0] and
//             PWDATA/PRDATA[15:0], same as ENV apb's testbench)
//   a_if    : memory interface A (DUT reads)
//   b_if    : memory interface B (DUT reads)
//   c_if    : memory interface C (DUT writes)
// The virtual interfaces go to the agents through uvm_config_db.
// -----------------------------------------------------------------------------

module matmul_mem_tb;

    import uvm_pkg::*;
    `include "uvm_macros.svh"
    import matmul_mem_pkg::*;

    // -------------------------------------------------------------------------
    // Clock (100 MHz) and reset
    // -------------------------------------------------------------------------

    logic PCLK;
    logic PRESETn;

    initial begin
        PCLK = 1'b0;
        forever #5 PCLK = ~PCLK;
    end

    initial begin
        PRESETn = 1'b0;
        repeat (5) @(negedge PCLK);
        PRESETn = 1'b1;
    end

    // -------------------------------------------------------------------------
    // Interfaces
    // -------------------------------------------------------------------------

    apb_if apb_vif (PCLK, PRESETn);
    mem_if a_if    (PCLK, PRESETn);
    mem_if b_if    (PCLK, PRESETn);
    mem_if c_if    (PCLK, PRESETn);

    logic [15:0] dut_prdata;
    assign apb_vif.PRDATA = {16'h0000, dut_prdata};

    // -------------------------------------------------------------------------
    // DUT
    // -------------------------------------------------------------------------

    apb_matmul_4x4 u_dut (
        .PCLK             (PCLK),
        .PRESETn          (PRESETn),
        .PADDR            (apb_vif.PADDR[7:0]),
        .PWRITE           (apb_vif.PWRITE),
        .PSEL             (apb_vif.PSEL),
        .PENABLE          (apb_vif.PENABLE),
        .PWDATA           (apb_vif.PWDATA[15:0]),
        .PRDATA           (dut_prdata),
        .PREADY           (apb_vif.PREADY),

        .a_addr           (a_if.addr),
        .a_data           (a_if.data),
        .a_mem_access     (a_if.enable),

        .b_addr           (b_if.addr),
        .b_data           (b_if.data),
        .b_mem_access     (b_if.enable),

        .c_addr           (c_if.addr),
        .c_data_out       (c_if.data),
        .c_data_available (c_if.enable)
    );

    // -------------------------------------------------------------------------
    // Virtual interfaces to the agents, then start the test
    // -------------------------------------------------------------------------

    initial begin
        uvm_config_db#(virtual apb_if)::set(null, "uvm_test_top*",             "apb_vif", apb_vif);
        uvm_config_db#(virtual mem_if)::set(null, "uvm_test_top.env.a_agent*", "vif",     a_if);
        uvm_config_db#(virtual mem_if)::set(null, "uvm_test_top.env.b_agent*", "vif",     b_if);
        uvm_config_db#(virtual mem_if)::set(null, "uvm_test_top.env.c_agent*", "vif",     c_if);
        run_test("matmul_mem_test");
    end

    // -------------------------------------------------------------------------
    // Waveform: FSDB with +define+FSDB (VCS + Verdi), VCD with +define+VCD
    // (Verilator + Surfer). +NO_WAVE skips the dump; +WAVEFILE=<name> sets the
    // file (default matmul_mem.fsdb / matmul_mem.vcd).
    // -------------------------------------------------------------------------
    initial begin
        string wavefile;
        if (!$test$plusargs("NO_WAVE")) begin
`ifdef FSDB
            if (!$value$plusargs("WAVEFILE=%s", wavefile)) begin
                wavefile = "matmul_mem.fsdb";
            end
            $fsdbDumpfile(wavefile);
            $fsdbDumpvars(0, matmul_mem_tb, "+mda");
`elsif VCD
            if (!$value$plusargs("WAVEFILE=%s", wavefile)) begin
                wavefile = "matmul_mem.vcd";
            end
            $dumpfile(wavefile);
            $dumpvars(0, matmul_mem_tb);
`endif
        end
    end

    // -------------------------------------------------------------------------
    // Global timeout (a hang ends the run with a clear message)
    // -------------------------------------------------------------------------

    initial begin
        #100us;
        `uvm_fatal("TIMEOUT", "matmul_mem_tb: simulation did not finish in 100 us")
    end

endmodule
