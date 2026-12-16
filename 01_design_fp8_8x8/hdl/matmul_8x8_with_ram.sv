`timescale 1ns/1ps

`include "matmul_defs.svh"

// -----------------------------------------------------------------------------
// matmul_8x8_with_ram: FP8 8x8 matrix multiplier with its RAMs and control FSM
// -----------------------------------------------------------------------------
// Derived from matmul_4x4_with_ram.sv. Changes:
//  - instantiates matmul_8x8 instead of matmul_4x4
//  - two RAMs per matrix (4 FP8 values per 32-bit word):
//      u_matrix_A0 : rows 0-3 of A   (word k = column k of those rows)
//      u_matrix_A1 : rows 4-7 of A
//      u_matrix_B0 : cols 0-3 of B   (word k = row k of those columns)
//      u_matrix_B1 : cols 4-7 of B
//      u_matrix_C0 : rows 0-3 of C   (word j = column j of those rows)
//      u_matrix_C1 : rows 4-7 of C
//  - external ports are 64 bits wide: {RAM1, RAM0}. Both RAMs of a matrix
//    share the external address, so one access reaches a full 8-element
//    column (A, C) or row (B).
//  - flags: sticky OR of the FP8 exception flags of all 64 MACs
//  - control FSM unchanged (IDLE / LAUNCH / RUN)
// -----------------------------------------------------------------------------

module matmul_8x8_with_ram (
    // Clock and reset
    input  logic                               clk,
    input  logic                               resetn,
    input  logic                               pe_resetn,

    // Matrix configuration
    input  logic [`AWIDTH-1:0]                 address_mat_a,
    input  logic [`AWIDTH-1:0]                 address_mat_b,
    input  logic [`AWIDTH-1:0]                 address_mat_c,
    input  logic [`ADDR_STRIDE_WIDTH-1:0]      address_stride_a,
    input  logic [`ADDR_STRIDE_WIDTH-1:0]      address_stride_b,
    input  logic [`ADDR_STRIDE_WIDTH-1:0]      address_stride_c,

    // External BRAM A interface: data = {A1, A0}, we = {we1, we0}
    input  logic [`AWIDTH-1:0]                 bram_addr_a_ext,
    output logic [2*`MAT_MUL_SIZE*`DWIDTH-1:0] bram_rdata_a_ext,
    input  logic [2*`MAT_MUL_SIZE*`DWIDTH-1:0] bram_wdata_a_ext,
    input  logic [2*`MASK_WIDTH-1:0]           bram_we_a_ext,

    // External BRAM B interface: data = {B1, B0}, we = {we1, we0}
    input  logic [`AWIDTH-1:0]                 bram_addr_b_ext,
    output logic [2*`MAT_MUL_SIZE*`DWIDTH-1:0] bram_rdata_b_ext,
    input  logic [2*`MAT_MUL_SIZE*`DWIDTH-1:0] bram_wdata_b_ext,
    input  logic [2*`MASK_WIDTH-1:0]           bram_we_b_ext,

    // External BRAM C interface: data = {C1, C0}, we = {we1, we0}
    input  logic [`AWIDTH-1:0]                 bram_addr_c_ext,
    output logic [2*`MAT_MUL_SIZE*`DWIDTH-1:0] bram_rdata_c_ext,
    input  logic [2*`MAT_MUL_SIZE*`DWIDTH-1:0] bram_wdata_c_ext,
    input  logic [2*`MASK_WIDTH-1:0]           bram_we_c_ext,

    // Control
    input  logic                               start,
    output logic                               done,

    // Flags
    output logic [`FP8_FLAGWIDTH-1:0]          flags   // sticky, valid after done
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
        .clk   (clk)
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
        .clk   (clk)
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
        .clk   (clk)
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
        .clk   (clk)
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
        .clk   (clk)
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
    // lands one cycle after done rises).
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
    // 8x8 systolic matrix multiplication engine
    // -------------------------------------------------------------------------

    matmul_8x8 u_matmul_8x8 (
        .clk                (clk),
        .reset              (reset),
        .pe_reset           (pe_reset),
        .start_mat_mul      (start_mat_mul),
        .done_mat_mul       (done_mat_mul),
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
        .flags              (core_flags)
    );

endmodule
