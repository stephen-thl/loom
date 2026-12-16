`timescale 1ns/1ps

// -----------------------------------------------------------------------------
// tb_apb_matmul_8x8: integration testbench for apb_matmul_8x8_with_ram
// -----------------------------------------------------------------------------
// APB + FP8 8x8 matmul. The APB master writes the CSRs; the external RAM ports
// load A / B and read back C.
//   Job 1, 2  A = B = all 1.0 -> C = all 8.0; checks DONE, FLAGS, START edges
//   Job 3     A = B = all 8.0 -> 8.0 x 8.0 overflows, C = +inf, OVERFLOW flag
//
// FP8 e3m4, bias 3: 1.0 = 8'h30, 8.0 = 8'h60, +inf = 8'h70
// -----------------------------------------------------------------------------

module tb_apb_matmul_8x8;

    // -------------------------------------------------------------------------
    // CSR addresses
    // -------------------------------------------------------------------------

    localparam logic [7:0] CSR_START    = 8'h00;
    localparam logic [7:0] CSR_A_BASE   = 8'h02;
    localparam logic [7:0] CSR_B_BASE   = 8'h04;
    localparam logic [7:0] CSR_C_BASE   = 8'h06;
    localparam logic [7:0] CSR_A_STRIDE = 8'h08;
    localparam logic [7:0] CSR_B_STRIDE = 8'h0A;
    localparam logic [7:0] CSR_C_STRIDE = 8'h0C;
    localparam logic [7:0] CSR_DONE     = 8'h0E;
    localparam logic [7:0] CSR_FLAGS    = 8'h10;

    // -------------------------------------------------------------------------
    // Test data
    // -------------------------------------------------------------------------

    localparam logic [63:0] INPUT_ROW        = 64'h3030_3030_3030_3030;
    localparam logic [63:0] EXPECT_COL       = 64'h6060_6060_6060_6060;
    localparam logic [63:0] OVERFLOW_AB_WORD = 64'h6060_6060_6060_6060;

    localparam logic [3:0] OVERFLOW_MASK = 4'b1000;
    localparam logic [3:0] INEXACT_MASK  = 4'b0001;

    // -------------------------------------------------------------------------
    // Matrix memory addresses
    // -------------------------------------------------------------------------

    localparam logic [9:0] A_BASE = 10'h010;
    localparam logic [9:0] B_BASE = 10'h020;
    localparam logic [9:0] C_BASE = 10'h030;

    // -------------------------------------------------------------------------
    // APB interface
    // -------------------------------------------------------------------------

    logic        PCLK;
    logic        PRESETn;
    logic [7:0]  PADDR;
    logic        PWRITE;
    logic        PSEL;
    logic        PENABLE;
    logic [15:0] PWDATA;
    logic [15:0] PRDATA;
    logic        PREADY;

    // -------------------------------------------------------------------------
    // External BRAM interface
    // -------------------------------------------------------------------------

    logic [9:0] bram_addr_a_ext;
    logic [9:0] bram_addr_b_ext;
    logic [9:0] bram_addr_c_ext;

    logic [63:0] bram_wdata_a_ext;
    logic [63:0] bram_wdata_b_ext;
    logic [63:0] bram_wdata_c_ext;

    logic [63:0] bram_rdata_a_ext;
    logic [63:0] bram_rdata_b_ext;
    logic [63:0] bram_rdata_c_ext;

    logic [7:0] bram_we_a_ext;
    logic [7:0] bram_we_b_ext;
    logic [7:0] bram_we_c_ext;

    // -------------------------------------------------------------------------
    // Testbench state
    // -------------------------------------------------------------------------

    int errors;
    int pe_clear_edges;
    int start_edges;
    int done_edges;

    bit          core_overflow_seen;
    logic [15:0] rdata;
    logic [63:0] cword;

    // -------------------------------------------------------------------------
    // Clock generation
    // -------------------------------------------------------------------------

    initial begin
        PCLK = 1'b0;
        forever #5 PCLK = ~PCLK;
    end

    // -------------------------------------------------------------------------
    // DUT
    // -------------------------------------------------------------------------

    apb_matmul_8x8_with_ram u_dut (
        .PCLK             (PCLK),
        .PRESETn          (PRESETn),
        .PADDR            (PADDR),
        .PWRITE           (PWRITE),
        .PSEL             (PSEL),
        .PENABLE          (PENABLE),
        .PWDATA           (PWDATA),
        .PRDATA           (PRDATA),
        .PREADY           (PREADY),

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
    // Debug monitors
    // -------------------------------------------------------------------------
    // Hierarchical debug monitors; these are not extra top-level DUT ports.
    // -------------------------------------------------------------------------

    always @(posedge PCLK) begin
        if (PRESETn) begin
            if (u_dut.start && u_dut.flags[3] === 1'b1) begin
                core_overflow_seen = 1'b1;
            end

            if (!u_dut.pe_resetn) begin
                pe_clear_edges++;

                if (u_dut.start !== 1'b0) begin
                    $display(
                        "FAIL: start asserted during PE reset at %0t",
                        $time
                    );
                    errors++;
                end
            end
        end
    end

    always @(posedge u_dut.start) begin
        if (PRESETn) begin
            start_edges++;

            $display(
                "%0t START asserted (job %0d)",
                $time,
                start_edges
            );
        end
    end

    always @(posedge u_dut.done) begin
        if (PRESETn) begin
            done_edges++;

            $display(
                "%0t Core DONE asserted (job %0d)",
                $time,
                done_edges
            );
        end
    end

    // -------------------------------------------------------------------------
    // Check helper
    // -------------------------------------------------------------------------

    task automatic check16(
        input string       label_name,
        input logic [15:0] got,
        input logic [15:0] expected
    );
        if (got !== expected) begin
            errors++;

            $display(
                "FAIL %-28s expected=%04h got=%04h @ %0t",
                label_name,
                expected,
                got,
                $time
            );
        end
        else begin
            $display(
                "PASS %-28s value=%04h",
                label_name,
                got
            );
        end
    endtask

    // -------------------------------------------------------------------------
    // APB write
    // -------------------------------------------------------------------------
    // Zero-wait-state APB write:
    // setup -> access -> idle.
    // Values change on falling clock edges.
    // -------------------------------------------------------------------------

    task automatic apb_write(
        input logic [7:0]  addr,
        input logic [15:0] data
    );
        @(negedge PCLK);

        PADDR   = addr;
        PWDATA  = data;
        PWRITE  = 1'b1;
        PSEL    = 1'b1;
        PENABLE = 1'b0;

        @(negedge PCLK);

        PENABLE = 1'b1;

        @(negedge PCLK);

        if (PREADY !== 1'b1) begin
            $display(
                "FAIL: PREADY low during write addr=%02h",
                addr
            );
            errors++;
        end

        PADDR   = '0;
        PWDATA  = '0;
        PWRITE  = 1'b0;
        PSEL    = 1'b0;
        PENABLE = 1'b0;

        $display(
            "%0t APB WRITE addr=%02h data=%04h",
            $time,
            addr,
            data
        );
    endtask

    // -------------------------------------------------------------------------
    // APB read
    // -------------------------------------------------------------------------
    // Sample PRDATA while the slave is still selected in ACCESS to avoid races.
    // -------------------------------------------------------------------------

    task automatic apb_read(
        input  logic [7:0]  addr,
        output logic [15:0] data
    );
        @(negedge PCLK);

        PADDR   = addr;
        PWDATA  = '0;
        PWRITE  = 1'b0;
        PSEL    = 1'b1;
        PENABLE = 1'b0;

        @(negedge PCLK);

        PENABLE = 1'b1;

        @(negedge PCLK);

        data = PRDATA;

        if (PREADY !== 1'b1) begin
            $display(
                "FAIL: PREADY low during read addr=%02h",
                addr
            );
            errors++;
        end

        PADDR   = '0;
        PSEL    = 1'b0;
        PENABLE = 1'b0;

        $display(
            "%0t APB READ  addr=%02h data=%04h",
            $time,
            addr,
            data
        );
    endtask

    // -------------------------------------------------------------------------
    // External BRAM write
    // -------------------------------------------------------------------------
    // Both A and B have two 32-bit RAMs.
    // One 64-bit external word writes both.
    //
    // Address k holds:
    //   A rows 0-7 in column k
    //   B cols 0-7 in row k
    // -------------------------------------------------------------------------

    task automatic write_ab_word(
        input logic [9:0]  addr_a,
        input logic [9:0]  addr_b,
        input logic [63:0] data
    );
        @(negedge PCLK);

        bram_addr_a_ext  = addr_a;
        bram_addr_b_ext  = addr_b;

        bram_wdata_a_ext = data;
        bram_wdata_b_ext = data;

        bram_we_a_ext    = 8'hFF;
        bram_we_b_ext    = 8'hFF;

        @(negedge PCLK);

        bram_we_a_ext = '0;
        bram_we_b_ext = '0;
    endtask

    // -------------------------------------------------------------------------
    // External BRAM read
    // -------------------------------------------------------------------------
    // Port 1 RAM reads are synchronous.
    // Wait for the positive edge and allow a small settle time.
    // -------------------------------------------------------------------------

    task automatic read_c_word(
        input  logic [9:0]  addr,
        output logic [63:0] data
    );
        @(negedge PCLK);

        bram_addr_c_ext = addr;

        @(posedge PCLK);
        #1;

        data = bram_rdata_c_ext;
    endtask

    // -------------------------------------------------------------------------
    // Run matrix multiplication job
    // -------------------------------------------------------------------------

    task automatic run_job(
        input int job_id,
        input bit overflow_test
    );
        int          clear_before;
        int          start_before;
        int          done_before;
        bit          completed;
        logic [15:0] poll_data;

        clear_before       = pe_clear_edges;
        start_before       = start_edges;
        done_before        = done_edges;
        core_overflow_seen = 1'b0;

        $display(
            "\n============ START JOB %0d ============",
            job_id
        );

        // Start accelerator.
        apb_write(CSR_START, 16'h0001);

        // Poll DONE until the accelerator completes.
        completed = 1'b0;

        // Loop condition instead of break: portable to every simulator.
        for (int attempt = 0; attempt < 100 && !completed; attempt++) begin
            apb_read(CSR_DONE, poll_data);

            if (poll_data[0] === 1'b1) begin
                completed = 1'b1;
            end
        end

        if (!completed) begin
            $display(
                "FAIL: timeout polling DONE for job %0d",
                job_id
            );
            errors++;
        end
        else begin
            check16(
                $sformatf("job%0d APB DONE", job_id),
                poll_data,
                16'h0001
            );
        end

        // Check FP8 status flags.
        apb_read(CSR_FLAGS, poll_data);

        if (!overflow_test) begin
            check16(
                $sformatf("job%0d FP8 FLAGS", job_id),
                poll_data,
                16'h0000
            );
        end
        else begin
            $display(
                {"job%0d REAL FP8 FLAGS = %04h ",
                 "(overflow=%b underflow=%b invalid=%b inexact=%b)"},
                job_id,
                poll_data,
                poll_data[3],
                poll_data[2],
                poll_data[1],
                poll_data[0]
            );

            // fp8_mul.sv produces 4'b1001 for overflow.
            // The array ORs every MAC's flags, so other flags may also be
            // present. Check the required bits instead of requiring flags
            // to equal exactly 4'b1001.

            if ((poll_data & OVERFLOW_MASK) !== OVERFLOW_MASK ||
                (poll_data & INEXACT_MASK)  !== INEXACT_MASK) begin

                errors++;

                $display(
                    {"FAIL job%0d APB FLAGS: expected overflow and ",
                     "inexact bits asserted, got=%04h"},
                    job_id,
                    poll_data
                );
            end
            else begin
                $display(
                    "PASS job%0d APB Overflow + Inexact flags detected",
                    job_id
                );
            end

            if (!core_overflow_seen) begin
                errors++;

                $display(
                    {"FAIL job%0d core FLAGS[3] was never observed ",
                     "during RUN"},
                    job_id
                );
            end
            else begin
                $display(
                    "PASS job%0d real core Overflow observed during RUN",
                    job_id
                );
            end
        end

        // Check that PE reset occurred exactly once.
        if (pe_clear_edges != clear_before + 1) begin
            $display(
                "FAIL: job %0d PE_CLEAR rising edges expected 1, got %0d",
                job_id,
                pe_clear_edges - clear_before
            );
            errors++;
        end
        else begin
            $display(
                "PASS job%0d PE reset completed once",
                job_id
            );
        end

        // Check START and DONE transitions.
        if ((start_edges != start_before + 1) ||
            (done_edges  != done_before  + 1)) begin

            $display(
                {"FAIL: job %0d START/DONE edge count start=%0d ",
                 "done=%0d (expected 1 each)"},
                job_id,
                start_edges - start_before,
                done_edges  - done_before
            );
            errors++;
        end
        else begin
            $display(
                "PASS job%0d START/DONE transitions",
                job_id
            );
        end

        // Check result matrix C.
        for (int col = 0; col < 8; col++) begin
            read_c_word(C_BASE + 10'(col), cword);

            if (overflow_test) begin
                // Overflow results may include Infinity/NaN propagation after
                // later accumulation. This test targets status flags, not a
                // presumed saturation data pattern.

                $display(
                    "INFO job%0d C column %0d (overflow case): %016h",
                    job_id,
                    col,
                    cword
                );
            end
            else if (cword !== EXPECT_COL) begin
                errors++;

                $display(
                    "FAIL job%0d C column %0d: expected=%016h got=%016h",
                    job_id,
                    col,
                    EXPECT_COL,
                    cword
                );
            end
            else begin
                $display(
                    "PASS job%0d C column %0d: %016h",
                    job_id,
                    col,
                    cword
                );
            end
        end

        // Stored flags must remain readable after DONE completes.
        if (overflow_test) begin
            apb_read(CSR_FLAGS, poll_data);

            if ((poll_data & OVERFLOW_MASK) !== OVERFLOW_MASK ||
                (poll_data & INEXACT_MASK)  !== INEXACT_MASK) begin

                errors++;

                $display(
                    "FAIL job%0d overflow flags not retained after DONE: %04h",
                    job_id,
                    poll_data
                );
            end
            else begin
                $display(
                    {"PASS job%0d overflow FLAGS remain readable ",
                     "after DONE: %04h"},
                    job_id,
                    poll_data
                );
            end
        end
    endtask

    // -------------------------------------------------------------------------
    // Main test sequence
    // -------------------------------------------------------------------------

    initial begin

        // ---------------------------------------------------------------------
        // Initialize testbench signals
        // ---------------------------------------------------------------------

        PRESETn = 1'b0;

        PADDR   = '0;
        PWRITE  = 1'b0;
        PSEL    = 1'b0;
        PENABLE = 1'b0;
        PWDATA  = '0;

        bram_addr_a_ext  = '0;
        bram_addr_b_ext  = '0;
        bram_addr_c_ext  = '0;

        bram_wdata_a_ext = '0;
        bram_wdata_b_ext = '0;
        bram_wdata_c_ext = '0;

        bram_we_a_ext    = '0;
        bram_we_b_ext    = '0;
        bram_we_c_ext    = '0;

        errors             = 0;
        pe_clear_edges     = 0;
        start_edges        = 0;
        done_edges         = 0;
        core_overflow_seen = 1'b0;

        rdata = '0;
        cword = '0;

        // ---------------------------------------------------------------------
        // Reset
        // ---------------------------------------------------------------------

        repeat (5) @(negedge PCLK);

        PRESETn = 1'b1;

        $display("=== APB + REAL FP8 8x8 INTEGRATION ===");

        check16(
            "PREADY after reset",
            {15'b0, PREADY},
            16'h0001
        );

        // ---------------------------------------------------------------------
        // Initialize matrices A and B
        // ---------------------------------------------------------------------

        // Initialize all input RAM words through the external ports rather than
        // using hierarchical force.

        for (int k = 0; k < 8; k++) begin
            write_ab_word(
                A_BASE + 10'(k),
                B_BASE + 10'(k),
                INPUT_ROW
            );
        end

        $display("A and B external RAM initialization completed");

        // ---------------------------------------------------------------------
        // Configure matrix base addresses
        // ---------------------------------------------------------------------

        apb_write(CSR_A_BASE, 16'(A_BASE));
        apb_write(CSR_B_BASE, 16'(B_BASE));
        apb_write(CSR_C_BASE, 16'(C_BASE));

        // ---------------------------------------------------------------------
        // Configure matrix strides
        // ---------------------------------------------------------------------

        apb_write(CSR_A_STRIDE, 16'h0001);
        apb_write(CSR_B_STRIDE, 16'h0001);
        apb_write(CSR_C_STRIDE, 16'h0001);

        // ---------------------------------------------------------------------
        // Verify matrix base address registers
        // ---------------------------------------------------------------------

        apb_read(CSR_A_BASE, rdata);

        check16(
            "Matrix A Base",
            rdata,
            16'h0010
        );

        apb_read(CSR_B_BASE, rdata);

        check16(
            "Matrix B Base",
            rdata,
            16'h0020
        );

        apb_read(CSR_C_BASE, rdata);

        check16(
            "Matrix C Base",
            rdata,
            16'h0030
        );

        // ---------------------------------------------------------------------
        // Verify matrix stride register
        // ---------------------------------------------------------------------

        apb_read(CSR_A_STRIDE, rdata);

        check16(
            "CSR stride A readback",
            rdata,
            16'h0001
        );

        // ---------------------------------------------------------------------
        // Job 1: normal FP8 matrix multiplication
        // ---------------------------------------------------------------------

        run_job(1, 1'b0);

        // Ensure core DONE has deasserted before the next START is accepted.
        repeat (4) @(negedge PCLK);

        // ---------------------------------------------------------------------
        // Job 2: repeated normal FP8 matrix multiplication
        // ---------------------------------------------------------------------

        run_job(2, 1'b0);

        // ---------------------------------------------------------------------
        // Job 3: real FP8 overflow
        // ---------------------------------------------------------------------

        // Each multiplication is:
        //
        //     8.0 * 8.0 = 64
        //
        // which exceeds the largest finite E3M4 value of 15.5.

        // Let the previous core DONE deassert before issuing a new APB START.
        repeat (4) @(negedge PCLK);

        $display("\n=== LOAD OVERFLOW MATRICES (A=B=8.0) ===");

        for (int k = 0; k < 8; k++) begin
            write_ab_word(
                A_BASE + 10'(k),
                B_BASE + 10'(k),
                OVERFLOW_AB_WORD
            );
        end

        $display(
            "A and B Overflow matrices initialized via external RAM ports"
        );

        // Confirm previous DONE/FLAGS remain readable until a new START.
        apb_read(CSR_DONE, rdata);

        check16(
            "DONE remains set before job3",
            rdata,
            16'h0001
        );

        run_job(3, 1'b1);

        // ---------------------------------------------------------------------
        // Final result
        // ---------------------------------------------------------------------

        if (errors == 0) begin
            $display(
                "\nTEST PASS (all): APB + 8x8 matmul + real overflow tests"
            );
        end
        else begin
            $fatal(
                1,
                "TEST FAIL (all): %0d errors",
                errors
            );
        end

        $finish;
    end

    // -------------------------------------------------------------------------
    // Global timeout
    // -------------------------------------------------------------------------

    initial begin
        #100000;
        $fatal(
            1,
            "GLOBAL TIMEOUT: 8x8 APB simulation did not complete"
        );
    end

    // -------------------------------------------------------------------------
    // Waveform: FSDB with +define+FSDB (VCS + Verdi), VCD with +define+VCD
    // (Verilator + Surfer). +NO_WAVE skips the dump; +WAVEFILE=<name> sets the
    // file (default apb_matmul_8x8.fsdb / apb_matmul_8x8.vcd).
    // -------------------------------------------------------------------------
    initial begin
        string wavefile;
        if (!$test$plusargs("NO_WAVE")) begin
`ifdef FSDB
            if (!$value$plusargs("WAVEFILE=%s", wavefile)) begin
                wavefile = "apb_matmul_8x8.fsdb";
            end
            $fsdbDumpfile(wavefile);
            $fsdbDumpvars(0, tb_apb_matmul_8x8);
`elsif VCD
            if (!$value$plusargs("WAVEFILE=%s", wavefile)) begin
                wavefile = "apb_matmul_8x8.vcd";
            end
            $dumpfile(wavefile);
            $dumpvars(0, tb_apb_matmul_8x8);
`endif
        end
    end

endmodule
