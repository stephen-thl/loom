`timescale 1ns/1ps

`include "matmul_defs.svh"

// -----------------------------------------------------------------------------
// matmul_4x4_with_ram: FP8 4x4 matrix multiplier with its RAMs and control FSM
// -----------------------------------------------------------------------------
// Derived from the integer matmul_with_ram.v baseline (module
// matrix_multiplication). Changes:
//  - the 4x4 block uses FP8 MACs (matmul_4x4.sv)
//  - new flags output: sticky OR of the FP8 exception flags of all 16 MACs,
//    cleared on start (see "Sticky exception flags" below)
//  - control FSM unchanged (IDLE / LAUNCH / RUN)
//
// Memory layout (one RAM per matrix, 4 FP8 values per 32-bit word):
//      u_matrix_A : word k = column k of A
//      u_matrix_B : word k = row k of B
//      u_matrix_C : word j = column j of C
// -----------------------------------------------------------------------------

module matmul_4x4_with_ram (
    // Clock and reset
    input  logic                             clk,
    input  logic                             resetn,
    input  logic                             pe_resetn,

    // Matrix configuration
    input  logic [`AWIDTH-1:0]               address_mat_a,
    input  logic [`AWIDTH-1:0]               address_mat_b,
    input  logic [`AWIDTH-1:0]               address_mat_c,
    input  logic [`ADDR_STRIDE_WIDTH-1:0]    address_stride_a,
    input  logic [`ADDR_STRIDE_WIDTH-1:0]    address_stride_b,
    input  logic [`ADDR_STRIDE_WIDTH-1:0]    address_stride_c,

    // External BRAM A interface
    input  logic [`AWIDTH-1:0]               bram_addr_a_ext,
    output logic [`MAT_MUL_SIZE*`DWIDTH-1:0] bram_rdata_a_ext,
    input  logic [`MAT_MUL_SIZE*`DWIDTH-1:0] bram_wdata_a_ext,
    input  logic [`MASK_WIDTH-1:0]           bram_we_a_ext,

    // External BRAM B interface
    input  logic [`AWIDTH-1:0]               bram_addr_b_ext,
    output logic [`MAT_MUL_SIZE*`DWIDTH-1:0] bram_rdata_b_ext,
    input  logic [`MAT_MUL_SIZE*`DWIDTH-1:0] bram_wdata_b_ext,
    input  logic [`MASK_WIDTH-1:0]           bram_we_b_ext,

    // External BRAM C interface
    input  logic [`AWIDTH-1:0]               bram_addr_c_ext,
    output logic [`MAT_MUL_SIZE*`DWIDTH-1:0] bram_rdata_c_ext,
    input  logic [`MAT_MUL_SIZE*`DWIDTH-1:0] bram_wdata_c_ext,
    input  logic [`MASK_WIDTH-1:0]           bram_we_c_ext,

    // Control
    input  logic                             start,
    output logic                             done,

    // Flags
    output logic [`FP8_FLAGWIDTH-1:0]        flags   // sticky, valid after done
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
        .clk   (clk)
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
        .clk   (clk)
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
        .clk   (clk)
    );

    // -------------------------------------------------------------------------
    // Matrix multiplication control FSM
    // -------------------------------------------------------------------------
    // Same as the baseline: raise start_mat_mul one cycle after start and hold
    // it until the matmul reports done.
    // -------------------------------------------------------------------------

    typedef enum logic [3:0] {IDLE = 4'b0000, LAUNCH = 4'b0001, RUN = 4'b1010} state_t;

    state_t state;
    logic   start_mat_mul;
    logic   done_mat_mul;

    always_ff @(posedge clk) begin
        if (!resetn) begin
            state         <= IDLE;
            start_mat_mul <= 1'b0;
        end
        else begin
            case (state)
                IDLE: begin
                    start_mat_mul <= 1'b0;
                    if (start) begin
                        state <= LAUNCH;
                    end
                end

                LAUNCH: begin
                    start_mat_mul <= 1'b1;
                    state         <= RUN;
                end

                RUN: begin
                    if (done_mat_mul) begin
                        start_mat_mul <= 1'b0;
                        state         <= IDLE;
                    end
                end

                default: begin
                    state <= IDLE;
                end
            endcase
        end
    end

    assign done = done_mat_mul;

    // -------------------------------------------------------------------------
    // Sticky exception flags
    // -------------------------------------------------------------------------
    // core_flags is the OR of the MAC flags in the current cycle only. flags
    // holds every exception seen since the last start, so it can be read
    // after done. It is cleared when a new start is accepted and accumulates
    // while start_mat_mul is high (including the done cycle; the last update
    // lands one cycle after done rises). apb_slave keeps the same sticky copy in
    // its APB FLAGS register.
    // -------------------------------------------------------------------------

    logic [`FP8_FLAGWIDTH-1:0] core_flags;

    always_ff @(posedge clk) begin
        if (!resetn) begin
            flags <= '0;
        end
        else if (state == IDLE && start) begin
            flags <= '0;
        end
        else if (start_mat_mul) begin
            flags <= flags | core_flags;
        end
    end

    // -------------------------------------------------------------------------
    // Internal reset signals
    // -------------------------------------------------------------------------

    logic reset;
    logic pe_reset;

    assign reset    = ~resetn;
    assign pe_reset = ~pe_resetn;

    // -------------------------------------------------------------------------
    // 4x4 systolic matrix multiplication engine
    // -------------------------------------------------------------------------

    matmul_4x4 u_matmul_4x4 (
        .clk                         (clk),
        .reset                       (reset),
        .pe_reset                    (pe_reset),
        .start_mat_mul               (start_mat_mul),
        .done_mat_mul                (done_mat_mul),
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
        .validity_mask_a_rows        ({`MAT_MUL_SIZE{1'b1}}),
        .validity_mask_a_cols_b_rows ({`MAT_MUL_SIZE{1'b1}}),
        .validity_mask_b_cols        ({`MAT_MUL_SIZE{1'b1}}),
        .final_mat_mul_size          (8'(`MAT_MUL_SIZE)),
        .a_loc                       (8'd0),
        .b_loc                       (8'd0),
        .flags                       (core_flags)
    );

endmodule
