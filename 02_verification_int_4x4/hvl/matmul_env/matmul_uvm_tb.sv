`timescale 1ns/1ps

// -----------------------------------------------------------------------------
// matmul_uvm_tb: UVM testbench top for apb_matmul_4x4_with_ram (ENV apb / sva)
// -----------------------------------------------------------------------------
// Based on apb_vip/tb/testbench.sv.
//
// * The APB bus is an apb_if instance driven by the UVM APB master agent
//   (matmul_apb_test -> matmul_apb_env -> apb_master_agent).
// * Loading matrices A/B through the external RAM ports and checking matrix C
//   goes through the external RAM ports; only the APB part is driven by the
//   UVM sequence.
//
// Jobs:
//   Job 1/2: A = B = all 1               -> C = all 4
//   Job 3  : distinct values             -> catches row/column swaps
//   Job 4  : A = B = all 0x10            -> C wraps to 0x00
// -----------------------------------------------------------------------------

module matmul_uvm_tb;

    import uvm_pkg::*;
    `include "uvm_macros.svh"

    import matmul_uvm_pkg::*;

    localparam int N = 4;   // matrix size

    // -------------------------------------------------------------------------
    // Clock and reset
    // -------------------------------------------------------------------------

    logic PCLK;
    logic PRESETn;

    initial begin
        PCLK = 1'b0;
        forever #5 PCLK = ~PCLK;
    end

    // -------------------------------------------------------------------------
    // APB interface (from apb_vip). The VIP bus is 32-bit address / 32-bit
    // data; the DUT uses 8-bit PADDR and 16-bit PWDATA/PRDATA.
    // -------------------------------------------------------------------------

    apb_if apb_vif (PCLK, PRESETn);

    logic [15:0] dut_prdata;

    assign apb_vif.PRDATA = {16'h0000, dut_prdata};

    // -------------------------------------------------------------------------
    // External BRAM interface
    // -------------------------------------------------------------------------

    logic [9:0]  bram_addr_a_ext,  bram_addr_b_ext,  bram_addr_c_ext;
    logic [31:0] bram_wdata_a_ext, bram_wdata_b_ext, bram_wdata_c_ext;
    logic [31:0] bram_rdata_a_ext, bram_rdata_b_ext, bram_rdata_c_ext;
    logic [3:0]  bram_we_a_ext,    bram_we_b_ext,    bram_we_c_ext;

    // -------------------------------------------------------------------------
    // DUT
    // -------------------------------------------------------------------------

    apb_matmul_4x4_with_ram u_dut (
        .PCLK             (PCLK),
        .PRESETn          (PRESETn),
        .PADDR            (apb_vif.PADDR[7:0]),
        .PWRITE           (apb_vif.PWRITE),
        .PSEL             (apb_vif.PSEL),
        .PENABLE          (apb_vif.PENABLE),
        .PWDATA           (apb_vif.PWDATA[15:0]),
        .PRDATA           (dut_prdata),
        .PREADY           (apb_vif.PREADY),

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
        .bram_we_c_ext    (bram_we_c_ext)
    );

    // -------------------------------------------------------------------------
    // UVM start-up
    // -------------------------------------------------------------------------

    initial begin
        // +TRACE_CONFIG_DB: same as +UVM_CONFIG_DB_TRACE +UVM_RESOURCE_DB_TRACE,
        // but also works with the no-DPI UVM used by Verilator (which cannot
        // read +UVM_*_TRACE from the command line). Turned on before the
        // set() calls below so they are traced too.
        if ($test$plusargs("TRACE_CONFIG_DB")) begin
            uvm_config_db_options::turn_on_tracing();
            uvm_resource_db_options::turn_on_tracing();
        end

        uvm_config_db#(virtual apb_if)::set(null, "uvm_test_top*", "apb_vif", apb_vif);
        uvm_config_db#(int)::set(null, "uvm_test_top", "num_jobs", NUM_JOBS);
        run_test("matmul_apb_test");
    end

    // -------------------------------------------------------------------------
    // Everything below is the RAM loading / C checking from tb/apb_matmul_tb.sv
    // -------------------------------------------------------------------------

    logic [7:0]  mat_a [N][N];
    logic [7:0]  mat_b [N][N];
    logic [31:0] expect_col [N];

    int errors;
    int pe_clear_edges;
    int start_edges;
    int done_edges;

    logic [31:0] cword;

    // -------------------------------------------------------------------------
    // Debug monitors (hierarchical, unchanged)
    // -------------------------------------------------------------------------

    always @(posedge PCLK) begin
        if (PRESETn) begin
            if (!u_dut.pe_resetn) begin
                pe_clear_edges++;

                if (u_dut.start !== 1'b0) begin
                    $display("FAIL: start asserted during PE reset at %0t", $time);
                    errors++;
                end
            end
        end
    end

    always @(posedge u_dut.start) begin
        if (PRESETn) begin
            start_edges++;
            $display("%0t START asserted (job %0d)", $time, start_edges);
        end
    end

    always @(posedge u_dut.done) begin
        if (PRESETn) begin
            done_edges++;
            $display("%0t Core DONE asserted (job %0d)", $time, done_edges);
        end
    end

    // -------------------------------------------------------------------------
    // External BRAM write (unchanged)
    // -------------------------------------------------------------------------

    task automatic write_ab_word(
        input logic [9:0]  addr_a,
        input logic [9:0]  addr_b,
        input logic [31:0] data_a,
        input logic [31:0] data_b
    );
        @(negedge PCLK);

        bram_addr_a_ext  = addr_a;
        bram_addr_b_ext  = addr_b;
        bram_wdata_a_ext = data_a;
        bram_wdata_b_ext = data_b;
        bram_we_a_ext    = 4'hF;
        bram_we_b_ext    = 4'hF;

        @(negedge PCLK);

        bram_we_a_ext = '0;
        bram_we_b_ext = '0;
    endtask

    // -------------------------------------------------------------------------
    // External BRAM read (unchanged)
    // -------------------------------------------------------------------------

    task automatic read_c_word(
        input  logic [9:0]  addr,
        output logic [31:0] data
    );
        @(negedge PCLK);

        bram_addr_c_ext = addr;

        @(posedge PCLK);
        #1;

        data = bram_rdata_c_ext;
    endtask

    // -------------------------------------------------------------------------
    // Matrix helpers (unchanged)
    // -------------------------------------------------------------------------

    task automatic fill_matrices(input logic [7:0] value);
        for (int i = 0; i < N; i++) begin
            for (int j = 0; j < N; j++) begin
                mat_a[i][j] = value;
                mat_b[i][j] = value;
            end
        end
    endtask

    task automatic load_matrices_and_expect();
        logic [31:0] word_a;
        logic [31:0] word_b;
        logic [7:0]  acc;

        for (int k = 0; k < N; k++) begin
            for (int i = 0; i < N; i++) begin
                word_a[8*i +: 8] = mat_a[i][k];   // column k of A
                word_b[8*i +: 8] = mat_b[k][i];   // row k of B
            end

            write_ab_word(A_BASE + 10'(k), B_BASE + 10'(k), word_a, word_b);
        end

        for (int j = 0; j < N; j++) begin
            for (int i = 0; i < N; i++) begin
                acc = '0;

                for (int k = 0; k < N; k++) begin
                    acc = acc + 8'(mat_a[i][k] * mat_b[k][j]);
                end

                expect_col[j][8*i +: 8] = acc;
            end
        end
    endtask

    task automatic print_matrices();
        $display("A =");
        for (int i = 0; i < N; i++) begin
            $display("  %02h %02h %02h %02h",
                     mat_a[i][0], mat_a[i][1], mat_a[i][2], mat_a[i][3]);
        end

        $display("B =");
        for (int i = 0; i < N; i++) begin
            $display("  %02h %02h %02h %02h",
                     mat_b[i][0], mat_b[i][1], mat_b[i][2], mat_b[i][3]);
        end

        $display("Expected C =");
        for (int i = 0; i < N; i++) begin
            $display("  %02h %02h %02h %02h",
                     expect_col[0][8*i +: 8], expect_col[1][8*i +: 8],
                     expect_col[2][8*i +: 8], expect_col[3][8*i +: 8]);
        end
    endtask

    // -------------------------------------------------------------------------
    // Per-job checks (the non-APB half of run_job() in tb/apb_matmul_tb.sv)
    // -------------------------------------------------------------------------

    task automatic check_job(
        input int job_id,
        input int clear_before,
        input int start_before,
        input int done_before
    );
        if (pe_clear_edges != clear_before + 1) begin
            $display("FAIL: job %0d PE_CLEAR rising edges expected 1, got %0d",
                     job_id, pe_clear_edges - clear_before);
            errors++;
        end
        else begin
            $display("PASS job%0d PE reset completed once", job_id);
        end

        if ((start_edges != start_before + 1) ||
            (done_edges  != done_before  + 1)) begin
            $display({"FAIL: job %0d START/DONE edge count start=%0d ",
                      "done=%0d (expected 1 each)"},
                     job_id, start_edges - start_before, done_edges - done_before);
            errors++;
        end
        else begin
            $display("PASS job%0d START/DONE transitions", job_id);
        end

        for (int col = 0; col < N; col++) begin
            read_c_word(C_BASE + 10'(col), cword);

            if (cword !== expect_col[col]) begin
                errors++;
                $display("FAIL job%0d C column %0d: expected=%08h got=%08h",
                         job_id, col, expect_col[col], cword);
            end
            else begin
                $display("PASS job%0d C column %0d: %08h", job_id, col, cword);
            end
        end
    endtask

    // -------------------------------------------------------------------------
    // RAM / checking process, synchronized with matmul_apb_test
    // -------------------------------------------------------------------------

    initial begin
        uvm_event ev_mem_loaded;
        uvm_event ev_seq_done;
        uvm_event ev_tb_done;
        int clear_before, start_before, done_before;

        ev_mem_loaded = uvm_event_pool::get_global("mem_loaded");
        ev_seq_done   = uvm_event_pool::get_global("seq_done");
        ev_tb_done    = uvm_event_pool::get_global("tb_done");

        PRESETn = 1'b0;

        bram_addr_a_ext  = '0;
        bram_addr_b_ext  = '0;
        bram_addr_c_ext  = '0;
        bram_wdata_a_ext = '0;
        bram_wdata_b_ext = '0;
        bram_wdata_c_ext = '0;
        bram_we_a_ext    = '0;
        bram_we_b_ext    = '0;
        bram_we_c_ext    = '0;

        errors         = 0;
        pe_clear_edges = 0;
        start_edges    = 0;
        done_edges     = 0;
        cword          = '0;

        repeat (5) @(negedge PCLK);
        PRESETn = 1'b1;

        $display("=== UVM APB + 4x4 INTEGER MATMUL ===");

        for (int job = 1; job <= NUM_JOBS; job++) begin

            // -----------------------------------------------------------------
            // Load A and B (same data as tb/apb_matmul_tb.sv)
            // -----------------------------------------------------------------

            case (job)
                1: begin
                    fill_matrices(8'h01);
                    load_matrices_and_expect();
                    $display("A and B initialized to all 1 (expected C = all 04)");
                end

                2: begin
                    // Same matrices as job 1 (checks PE reset between jobs)
                end

                3: begin
                    $display("\n=== LOAD DISTINCT-VALUE MATRICES ===");
                    for (int i = 0; i < N; i++) begin
                        for (int j = 0; j < N; j++) begin
                            mat_a[i][j] = 8'(4*i + j + 1);
                            mat_b[i][j] = 8'(2*(4*j + i) + 1);
                        end
                    end
                    load_matrices_and_expect();
                    print_matrices();
                end

                default: begin
                    $display("\n=== LOAD WRAP-AROUND MATRICES (A = B = 0x10) ===");
                    fill_matrices(8'h10);
                    load_matrices_and_expect();
                end
            endcase

            clear_before = pe_clear_edges;
            start_before = start_edges;
            done_before  = done_edges;

            // -----------------------------------------------------------------
            // Hand over to the UVM sequence (CSR setup, START, DONE polling)
            // -----------------------------------------------------------------

            $display("\n============ START JOB %0d ============", job);
            ev_mem_loaded.trigger();
            ev_seq_done.wait_trigger();

            // -----------------------------------------------------------------
            // Check C
            // -----------------------------------------------------------------

            check_job(job, clear_before, start_before, done_before);

            // Let core DONE deassert before the next START
            repeat (4) @(negedge PCLK);
        end

        if (errors == 0) begin
            $display("\nALL APB + 4x4 INTEGER MATMUL TESTS PASSED");
        end
        else begin
            $display("\nAPB + 4x4 INTEGER MATMUL TESTS FAILED: %0d errors", errors);
            `uvm_error("TB", $sformatf("%0d matrix check errors", errors))
        end

        ev_tb_done.trigger();
    end

    // -------------------------------------------------------------------------
    // Global timeout
    // -------------------------------------------------------------------------

    initial begin
        #200000;
        $fatal(1, "GLOBAL TIMEOUT: UVM APB matmul simulation did not complete");
    end

    // -------------------------------------------------------------------------
    // Waveform: FSDB with +define+FSDB (VCS + Verdi), VCD with +define+VCD
    // (Verilator + Surfer). +NO_WAVE skips the dump; +WAVEFILE=<name> sets the
    // file (default matmul_uvm.fsdb / matmul_uvm.vcd).
    // -------------------------------------------------------------------------
    initial begin
        string wavefile;
        if (!$test$plusargs("NO_WAVE")) begin
`ifdef FSDB
            if (!$value$plusargs("WAVEFILE=%s", wavefile)) begin
                wavefile = "matmul_uvm.fsdb";
            end
            $fsdbDumpfile(wavefile);
`ifdef MATMUL_SVA
            // SVA build (make ... ENV=sva): "+all" also records the SVA assertions
            // (shown in Verdi's waveform and Assertion views); $fsdbDumpSVA
            // records every assertion's status.
            $fsdbDumpvars(0, matmul_uvm_tb, "+all");
            $fsdbDumpSVA(0, matmul_uvm_tb);
`else
            $fsdbDumpvars(0, matmul_uvm_tb);
`endif
`elsif VCD
            if (!$value$plusargs("WAVEFILE=%s", wavefile)) begin
                wavefile = "matmul_uvm.vcd";
            end
            $dumpfile(wavefile);
            $dumpvars(0, matmul_uvm_tb);
`endif
        end
    end

endmodule
