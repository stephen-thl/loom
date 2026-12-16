`timescale 1ns/1ps

`include "apb_defs.svh"

// -----------------------------------------------------------------------------
// apb_matmul_4x4_with_ram: APB-controlled integer 4x4 matrix multiplier with RAMs
// -----------------------------------------------------------------------------
// DUT of ENV apb / sva. The integer matmul_with_ram.v baseline (module
// matrix_multiplication) with its control FSM replaced by apb_slave,
// instantiated here, so this module is the top level on its own:
//   apb_slave    configuration/status registers, START/DONE control, PE reset,
//                sticky FLAGS
//   ram x 3      u_matrix_A, u_matrix_B, u_matrix_C (4 8-bit values per 32-bit word)
//   matmul_4x4   4x4 systolic core (integer MACs; its BRAM read enables are
//                only used by apb_matmul_4x4)
//
// Memory layout:
//      u_matrix_A : word k = column k of A
//      u_matrix_B : word k = row k of B
//      u_matrix_C : word j = column j of C
//
// Reset: PRESETn (active low) resets apb_slave asynchronously. The core uses
// a synchronous, active-high reset, so PRESETn is inverted below; pe_resetn
// from apb_slave clears the PEs for one cycle before each job.
// -----------------------------------------------------------------------------

module apb_matmul_4x4_with_ram (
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
    output logic [`MAT_MUL_SIZE*`DWIDTH-1:0]  bram_rdata_a_ext,
    input  logic [`MAT_MUL_SIZE*`DWIDTH-1:0]  bram_wdata_a_ext,
    input  logic [`MASK_WIDTH-1:0]            bram_we_a_ext,

    // External access to RAM B
    input  logic [`AWIDTH-1:0]                  bram_addr_b_ext,
    output logic [`MAT_MUL_SIZE*`DWIDTH-1:0]  bram_rdata_b_ext,
    input  logic [`MAT_MUL_SIZE*`DWIDTH-1:0]  bram_wdata_b_ext,
    input  logic [`MASK_WIDTH-1:0]            bram_we_b_ext,

    // External access to RAM C
    input  logic [`AWIDTH-1:0]                  bram_addr_c_ext,
    output logic [`MAT_MUL_SIZE*`DWIDTH-1:0]  bram_rdata_c_ext,
    input  logic [`MAT_MUL_SIZE*`DWIDTH-1:0]  bram_wdata_c_ext,
    input  logic [`MASK_WIDTH-1:0]            bram_we_c_ext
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

    // -------------------------------------------------------------------------
    // Internal BRAM signals
    // -------------------------------------------------------------------------

    logic [`AWIDTH-1:0]               bram_addr_a;
    logic [`MAT_MUL_SIZE*`DWIDTH-1:0] bram_rdata_a;
    logic [`MAT_MUL_SIZE*`DWIDTH-1:0] bram_wdata_a;
    logic [`MASK_WIDTH-1:0]           bram_we_a;

    logic [`AWIDTH-1:0]               bram_addr_b;
    logic [`MAT_MUL_SIZE*`DWIDTH-1:0] bram_rdata_b;
    logic [`MAT_MUL_SIZE*`DWIDTH-1:0] bram_wdata_b;
    logic [`MASK_WIDTH-1:0]           bram_we_b;

    logic [`AWIDTH-1:0]               bram_addr_c;
    logic [`MAT_MUL_SIZE*`DWIDTH-1:0] bram_rdata_c;
    logic [`MAT_MUL_SIZE*`DWIDTH-1:0] bram_wdata_c;
    logic [`MASK_WIDTH-1:0]           bram_we_c;

    // -------------------------------------------------------------------------
    // BRAM C connections
    // -------------------------------------------------------------------------
    // bram_addr_c  : connected to u_matmul_4x4
    // bram_rdata_c : not used
    // bram_wdata_c : connected to u_matmul_4x4
    // bram_we_c    : asserted when C output data is available
    // -------------------------------------------------------------------------

    logic c_data_available;

    assign bram_we_c = c_data_available ? {`MASK_WIDTH{1'b1}} : '0;

    // -------------------------------------------------------------------------
    // BRAM A connections
    // -------------------------------------------------------------------------
    // bram_addr_a  : connected to u_matmul_4x4
    // bram_rdata_a : connected to u_matmul_4x4
    // bram_wdata_a : tied to zero because BRAM A is read-only internally
    // bram_we_a    : disabled
    // -------------------------------------------------------------------------

    assign bram_wdata_a = '0;
    assign bram_we_a    = '0;

    // -------------------------------------------------------------------------
    // BRAM B connections
    // -------------------------------------------------------------------------
    // bram_addr_b  : connected to u_matmul_4x4
    // bram_rdata_b : connected to u_matmul_4x4
    // bram_wdata_b : tied to zero because BRAM B is read-only internally
    // bram_we_b    : disabled
    // -------------------------------------------------------------------------

    assign bram_wdata_b = '0;
    assign bram_we_b    = '0;

    // -------------------------------------------------------------------------
    // Unconnected matrix multiplication ports
    // -------------------------------------------------------------------------

    logic [`BB_MAT_MUL_SIZE*`DWIDTH-1:0] a_data_out_nc;
    logic [`BB_MAT_MUL_SIZE*`DWIDTH-1:0] b_data_out_nc;
    logic [`BB_MAT_MUL_SIZE*`DWIDTH-1:0] a_data_in_nc;
    logic [`BB_MAT_MUL_SIZE*`DWIDTH-1:0] b_data_in_nc;
    logic                                a_mem_access_nc;
    logic                                b_mem_access_nc;

    // -------------------------------------------------------------------------
    // Matrix A RAM
    // -------------------------------------------------------------------------
    // Port 0 is connected to the matrix multiplication engine.
    // Port 1 is exposed to the external interface.
    // -------------------------------------------------------------------------

    ram u_matrix_A (
        .addr0 (bram_addr_a),
        .d0    (bram_wdata_a),
        .we0   (bram_we_a),
        .q0    (bram_rdata_a),
        .addr1 (bram_addr_a_ext),
        .d1    (bram_wdata_a_ext),
        .we1   (bram_we_a_ext),
        .q1    (bram_rdata_a_ext),
        .clk   (PCLK)
    );

    // -------------------------------------------------------------------------
    // Matrix B RAM
    // -------------------------------------------------------------------------

    ram u_matrix_B (
        .addr0 (bram_addr_b),
        .d0    (bram_wdata_b),
        .we0   (bram_we_b),
        .q0    (bram_rdata_b),
        .addr1 (bram_addr_b_ext),
        .d1    (bram_wdata_b_ext),
        .we1   (bram_we_b_ext),
        .q1    (bram_rdata_b_ext),
        .clk   (PCLK)
    );

    // -------------------------------------------------------------------------
    // Matrix C RAM
    // -------------------------------------------------------------------------

    ram u_matrix_C (
        .addr0 (bram_addr_c),
        .d0    (bram_wdata_c),
        .we0   (bram_we_c),
        .q0    (bram_rdata_c),
        .addr1 (bram_addr_c_ext),
        .d1    (bram_wdata_c_ext),
        .we1   (bram_we_c_ext),
        .q1    (bram_rdata_c_ext),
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
    // 4x4 systolic matrix multiplication engine
    // -------------------------------------------------------------------------

    matmul_4x4 u_matmul_4x4 (
        .clk                         (PCLK),
        .reset                       (reset),
        .pe_reset                    (pe_reset),
        .start_mat_mul               (start),
        .done_mat_mul                (done),
        .address_mat_a               (address_mat_a),
        .address_mat_b               (address_mat_b),
        .address_mat_c               (address_mat_c),
        .address_stride_a            (address_stride_a),
        .address_stride_b            (address_stride_b),
        .address_stride_c            (address_stride_c),
        .a_data                      (bram_rdata_a),
        .b_data                      (bram_rdata_b),
        .a_data_in                   (a_data_in_nc),
        .b_data_in                   (b_data_in_nc),
        .c_data_in                   ('0),
        .c_data_out                  (bram_wdata_c),
        .a_data_out                  (a_data_out_nc),
        .b_data_out                  (b_data_out_nc),
        .a_addr                      (bram_addr_a),
        .b_addr                      (bram_addr_b),
        .c_addr                      (bram_addr_c),
        .c_data_available            (c_data_available),
        .a_mem_access                (a_mem_access_nc),
        .b_mem_access                (b_mem_access_nc),
        .validity_mask_a_rows        ({`MAT_MUL_SIZE{1'b1}}),
        .validity_mask_a_cols_b_rows ({`MAT_MUL_SIZE{1'b1}}),
        .validity_mask_b_cols        ({`MAT_MUL_SIZE{1'b1}}),
        .final_mat_mul_size          (8'(`MAT_MUL_SIZE)),
        .a_loc                       (8'd0),
        .b_loc                       (8'd0),
        .flags                       (flags)
    );

endmodule
