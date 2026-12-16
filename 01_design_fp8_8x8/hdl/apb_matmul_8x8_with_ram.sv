`timescale 1ns/1ps

`include "apb_defs.svh"

// -----------------------------------------------------------------------------
// apb_matmul_8x8_with_ram: APB-controlled FP8 8x8 matrix multiplier with its RAMs
// -----------------------------------------------------------------------------
// Derived from matmul_8x8_with_ram.sv: the control FSM is replaced by
// apb_slave, instantiated here, so this module is the step 4 top level:
//   apb_slave    configuration/status registers, START/DONE control, PE reset,
//                sticky FLAGS
//   ram x 6      A0/A1, B0/B1, C0/C1 (two 32-bit RAMs per matrix)
//   matmul_8x8   8x8 systolic core
//
// The external RAM ports load A/B and read C. They are 64 bits wide:
// data = {RAM1, RAM0}, write mask = {mask1[3:0], mask0[3:0]}.
//
// Reset: PRESETn (active low) resets apb_slave asynchronously. The core uses
// a synchronous, active-high reset, so PRESETn is inverted below; pe_resetn
// from apb_slave clears the PEs for one cycle before each job.
// -----------------------------------------------------------------------------

module apb_matmul_8x8_with_ram (
    // APB interface
    input  logic                                PCLK,
    input  logic                                PRESETn,
    input  logic [`APB_ADDRWIDTH-1:0]           PADDR,
    input  logic                                PWRITE,
    input  logic                                PSEL,
    input  logic                                PENABLE,
    input  logic [`APB_DATAWIDTH-1:0]           PWDATA,
    output logic [`APB_DATAWIDTH-1:0]           PRDATA,
    output logic                                PREADY,

    // External access to RAM A
    input  logic [`AWIDTH-1:0]                  bram_addr_a_ext,
    output logic [2*`MAT_MUL_SIZE*`DWIDTH-1:0]  bram_rdata_a_ext,
    input  logic [2*`MAT_MUL_SIZE*`DWIDTH-1:0]  bram_wdata_a_ext,
    input  logic [2*`MASK_WIDTH-1:0]            bram_we_a_ext,

    // External access to RAM B
    input  logic [`AWIDTH-1:0]                  bram_addr_b_ext,
    output logic [2*`MAT_MUL_SIZE*`DWIDTH-1:0]  bram_rdata_b_ext,
    input  logic [2*`MAT_MUL_SIZE*`DWIDTH-1:0]  bram_wdata_b_ext,
    input  logic [2*`MASK_WIDTH-1:0]            bram_we_b_ext,

    // External access to RAM C
    input  logic [`AWIDTH-1:0]                  bram_addr_c_ext,
    output logic [2*`MAT_MUL_SIZE*`DWIDTH-1:0]  bram_rdata_c_ext,
    input  logic [2*`MAT_MUL_SIZE*`DWIDTH-1:0]  bram_wdata_c_ext,
    input  logic [2*`MASK_WIDTH-1:0]            bram_we_c_ext
);

    // -------------------------------------------------------------------------
    // Signals between the APB slave and the matmul core
    // -------------------------------------------------------------------------

    logic                         start;
    logic                         pe_resetn;
    logic                         done;
    logic [`FP8_FLAGWIDTH-1:0]    flags;
    logic [`MAT_ADDRWIDTH-1:0]    address_mat_a, address_mat_b, address_mat_c;
    logic [`MAT_STRIDEWIDTH-1:0]  address_stride_a, address_stride_b, address_stride_c;

    // -------------------------------------------------------------------------
    // APB slave: registers, START / DONE, PE reset, sticky FLAGS
    // -------------------------------------------------------------------------

    apb_slave u_apb (
        .PCLK             (PCLK),
        .PRESETn          (PRESETn),
        .PADDR            (PADDR),
        .PWRITE           (PWRITE),
        .PSEL             (PSEL),
        .PENABLE          (PENABLE),
        .PWDATA           (PWDATA),
        .PRDATA           (PRDATA),
        .PREADY           (PREADY),

        .start            (start),
        .pe_resetn        (pe_resetn),
        .done             (done),
        .flags            (flags),

        .address_mat_a    (address_mat_a),
        .address_mat_b    (address_mat_b),
        .address_mat_c    (address_mat_c),
        .address_stride_a (address_stride_a),
        .address_stride_b (address_stride_b),
        .address_stride_c (address_stride_c)
    );

    localparam int W = `MAT_MUL_SIZE*`DWIDTH;   // one RAM word (32 bits)

    // -------------------------------------------------------------------------
    // Internal BRAM signals (port 0 of every RAM, matmul side)
    // -------------------------------------------------------------------------

    logic [`AWIDTH-1:0]     bram_addr_a0, bram_addr_a1;
    logic [W-1:0]           bram_rdata_a0, bram_rdata_a1;

    logic [`AWIDTH-1:0]     bram_addr_b0, bram_addr_b1;
    logic [W-1:0]           bram_rdata_b0, bram_rdata_b1;

    logic [`AWIDTH-1:0]     bram_addr_c0, bram_addr_c1;
    logic [W-1:0]           bram_rdata_c0_nc, bram_rdata_c1_nc;
    logic [W-1:0]           bram_wdata_c0, bram_wdata_c1;
    logic [`MASK_WIDTH-1:0] bram_we_c0, bram_we_c1;

    // -------------------------------------------------------------------------
    // BRAM C connections
    // -------------------------------------------------------------------------
    // C is only written by the matmul: write enable = c_data_available
    // -------------------------------------------------------------------------

    logic c_data_available_0;
    logic c_data_available_1;

    assign bram_we_c0 = c_data_available_0 ? {`MASK_WIDTH{1'b1}} : '0;
    assign bram_we_c1 = c_data_available_1 ? {`MASK_WIDTH{1'b1}} : '0;

    // -------------------------------------------------------------------------
    // Matrix A RAMs
    // -------------------------------------------------------------------------
    // Port 0 is connected to the matrix multiplication engine (read only).
    // Port 1 is exposed to the external interface.
    // -------------------------------------------------------------------------

    ram u_matrix_A0 (
        .addr0 (bram_addr_a0),
        .d0    ('0),
        .we0   ('0),
        .q0    (bram_rdata_a0),
        .addr1 (bram_addr_a_ext),
        .d1    (bram_wdata_a_ext[W-1:0]),
        .we1   (bram_we_a_ext[`MASK_WIDTH-1:0]),
        .q1    (bram_rdata_a_ext[W-1:0]),
        .clk   (PCLK)
    );

    ram u_matrix_A1 (
        .addr0 (bram_addr_a1),
        .d0    ('0),
        .we0   ('0),
        .q0    (bram_rdata_a1),
        .addr1 (bram_addr_a_ext),
        .d1    (bram_wdata_a_ext[2*W-1:W]),
        .we1   (bram_we_a_ext[2*`MASK_WIDTH-1:`MASK_WIDTH]),
        .q1    (bram_rdata_a_ext[2*W-1:W]),
        .clk   (PCLK)
    );

    // -------------------------------------------------------------------------
    // Matrix B RAMs
    // -------------------------------------------------------------------------

    ram u_matrix_B0 (
        .addr0 (bram_addr_b0),
        .d0    ('0),
        .we0   ('0),
        .q0    (bram_rdata_b0),
        .addr1 (bram_addr_b_ext),
        .d1    (bram_wdata_b_ext[W-1:0]),
        .we1   (bram_we_b_ext[`MASK_WIDTH-1:0]),
        .q1    (bram_rdata_b_ext[W-1:0]),
        .clk   (PCLK)
    );

    ram u_matrix_B1 (
        .addr0 (bram_addr_b1),
        .d0    ('0),
        .we0   ('0),
        .q0    (bram_rdata_b1),
        .addr1 (bram_addr_b_ext),
        .d1    (bram_wdata_b_ext[2*W-1:W]),
        .we1   (bram_we_b_ext[2*`MASK_WIDTH-1:`MASK_WIDTH]),
        .q1    (bram_rdata_b_ext[2*W-1:W]),
        .clk   (PCLK)
    );

    // -------------------------------------------------------------------------
    // Matrix C RAMs
    // -------------------------------------------------------------------------

    ram u_matrix_C0 (
        .addr0 (bram_addr_c0),
        .d0    (bram_wdata_c0),
        .we0   (bram_we_c0),
        .q0    (bram_rdata_c0_nc),
        .addr1 (bram_addr_c_ext),
        .d1    (bram_wdata_c_ext[W-1:0]),
        .we1   (bram_we_c_ext[`MASK_WIDTH-1:0]),
        .q1    (bram_rdata_c_ext[W-1:0]),
        .clk   (PCLK)
    );

    ram u_matrix_C1 (
        .addr0 (bram_addr_c1),
        .d0    (bram_wdata_c1),
        .we0   (bram_we_c1),
        .q0    (bram_rdata_c1_nc),
        .addr1 (bram_addr_c_ext),
        .d1    (bram_wdata_c_ext[2*W-1:W]),
        .we1   (bram_we_c_ext[2*`MASK_WIDTH-1:`MASK_WIDTH]),
        .q1    (bram_rdata_c_ext[2*W-1:W]),
        .clk   (PCLK)
    );

    // -------------------------------------------------------------------------
    // Internal reset signals
    // -------------------------------------------------------------------------

    logic reset;
    logic pe_reset;

    assign reset    = ~PRESETn;
    assign pe_reset = ~pe_resetn;

    // -------------------------------------------------------------------------
    // 8x8 systolic matrix multiplication engine
    // -------------------------------------------------------------------------

    matmul_8x8 u_matmul_8x8 (
        .clk                (PCLK),
        .reset              (reset),
        .pe_reset           (pe_reset),
        .start_mat_mul      (start),
        .done_mat_mul       (done),
        .address_mat_a      (address_mat_a),
        .address_mat_b      (address_mat_b),
        .address_mat_c      (address_mat_c),
        .address_stride_a   (address_stride_a),
        .address_stride_b   (address_stride_b),
        .address_stride_c   (address_stride_c),
        .a_data             ({bram_rdata_a1, bram_rdata_a0}),
        .b_data             ({bram_rdata_b1, bram_rdata_b0}),
        .c_data_out         ({bram_wdata_c1, bram_wdata_c0}),
        .a_addr_0           (bram_addr_a0),
        .a_addr_1           (bram_addr_a1),
        .b_addr_0           (bram_addr_b0),
        .b_addr_1           (bram_addr_b1),
        .c_addr_0           (bram_addr_c0),
        .c_addr_1           (bram_addr_c1),
        .c_data_available_0 (c_data_available_0),
        .c_data_available_1 (c_data_available_1),
        .flags              (flags)
    );

endmodule
