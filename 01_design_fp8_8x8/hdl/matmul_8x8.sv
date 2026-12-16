`timescale 1ns/1ps

`include "matmul_defs.svh"

// -----------------------------------------------------------------------------
// matmul_8x8: 8x8 systolic matrix multiplier built from four 4x4 blocks
// -----------------------------------------------------------------------------
// The four matmul_4x4 blocks form a 2x2 grid. Inside each block the
// PEs are a 4x4 mesh; together the four blocks behave as one 8x8 mesh.
//
//                 B cols 0-3 (BRAM B0)     B cols 4-7 (BRAM B1)
//                        |                        |
//                        v                        v
//   A rows 0-3  -->  +---------+  a_data_out  +---------+
//   (BRAM A0)        | u_mm_00 | -----------> | u_mm_01 |
//                    | loc 0,0 |              | loc 0,1 |
//                    +---------+              +---------+
//                        | b_data_out             | b_data_out
//                        v                        v
//   A rows 4-7  -->  +---------+  a_data_out  +---------+
//   (BRAM A1)        | u_mm_10 | -----------> | u_mm_11 |
//                    | loc 1,0 |              | loc 1,1 |
//                    +---------+              +---------+
//
//   Block u_mm_RC computes C[4R+3:4R][4C+3:4C]  (R = block row, C = block col)
//
// a_loc / b_loc (inputs of matmul_4x4):
//   a_loc = block ROW    -> rows of A handled by the block; also delays the
//                           block's B-from-memory reads by 4*a_loc cycles
//   b_loc = block COLUMN -> cols of B handled by the block; also delays the
//                           block's A-from-memory reads by 4*b_loc cycles
// Inside matmul_4x4.sv:
//   A block with b_loc == 0 (left column) takes A from its a_data port (memory);
//   otherwise from a_data_in (left neighbour).
//   A block with a_loc == 0 (top row) takes B from its b_data port (memory);
//   otherwise from b_data_in (block above).
//
// Memory ports actually used:
//   A0 <- u_mm_00.a_addr, A1 <- u_mm_10.a_addr (left column reads A)
//   B0 <- u_mm_00.b_addr, B1 <- u_mm_01.b_addr (top row reads B)
//   The other a_addr/b_addr outputs are left unconnected.
//
// Output (matrix C):
//   All four blocks latch their results on the same cycle (row_latch_en only
//   depends on final_mat_mul_size). Each block then shifts out its own 4
//   columns, followed by whatever arrives on c_data_in. Chaining
//   u_mm_01.c_data_out -> u_mm_00.c_data_in makes u_mm_00 emit global
//   columns 0..7 of rows 0-3 (written to BRAM C0); u_mm_11 -> u_mm_10 does
//   the same for rows 4-7 (BRAM C1).
//
// Done and C write address:
//   matmul_4x4.sv is unchanged, so each 4x4 block still asserts its own done at
//   the 4x4 cycle count (set at clk_cnt 17), before the 8x8 results are
//   latched (clk_cnt 26). That early done also resets the block's c_addr. So
//   this module ignores the blocks' done and c_addr: it counts the C columns
//   as they are written, generates the C address from address_mat_c, stops
//   writing after 8 columns, and asserts done the cycle after the 8th column.
//   done then stays high until the control FSM drops start_mat_mul.
//
// Data packing on the 64-bit ports: [31:0] = memory 0 (rows/cols 0-3),
//                                   [63:32] = memory 1 (rows/cols 4-7)
//
// flags: OR of the four blocks' flags in the current cycle (not sticky).
// -----------------------------------------------------------------------------

module matmul_8x8 (
    input  logic                                 clk,
    input  logic                                 reset,
    input  logic                                 pe_reset,
    input  logic                                 start_mat_mul,
    output logic                                 done_mat_mul,

    input  logic [`AWIDTH-1:0]                   address_mat_a,
    input  logic [`AWIDTH-1:0]                   address_mat_b,
    input  logic [`AWIDTH-1:0]                   address_mat_c,
    input  logic [`ADDR_STRIDE_WIDTH-1:0]        address_stride_a,
    input  logic [`ADDR_STRIDE_WIDTH-1:0]        address_stride_b,
    input  logic [`ADDR_STRIDE_WIDTH-1:0]        address_stride_c,

    input  logic [2*`MAT_MUL_SIZE*`DWIDTH-1:0]   a_data,        // {A1 (rows 4-7), A0 (rows 0-3)}
    input  logic [2*`MAT_MUL_SIZE*`DWIDTH-1:0]   b_data,        // {B1 (cols 4-7), B0 (cols 0-3)}
    output logic [2*`MAT_MUL_SIZE*`DWIDTH-1:0]   c_data_out,    // {C1 (rows 4-7), C0 (rows 0-3)}

    // Addresses for each memory (two memories per matrix)
    output logic [`AWIDTH-1:0]                   a_addr_0,
    output logic [`AWIDTH-1:0]                   a_addr_1,
    output logic [`AWIDTH-1:0]                   b_addr_0,
    output logic [`AWIDTH-1:0]                   b_addr_1,
    output logic [`AWIDTH-1:0]                   c_addr_0,
    output logic [`AWIDTH-1:0]                   c_addr_1,
    output logic                                 c_data_available_0,
    output logic                                 c_data_available_1,
    output logic [`FP8_FLAGWIDTH-1:0]            flags
);

    // -------------------------------------------------------------------------
    // Local parameters
    // -------------------------------------------------------------------------

    localparam int W     = `MAT_MUL_SIZE*`DWIDTH;   // width of one memory word (32)
    localparam int FINAL = 8;                       // size of the full matmul

    // -------------------------------------------------------------------------
    // Systolic connections between blocks
    // -------------------------------------------------------------------------
    // A moves right
    logic [W-1:0] a_00_to_01, a_10_to_11;

    // B moves down
    logic [W-1:0] b_00_to_10, b_01_to_11;

    // C shifts left toward the writing block
    logic [W-1:0] c_01_to_00, c_11_to_10;

    // -------------------------------------------------------------------------
    // Unused block outputs
    // -------------------------------------------------------------------------

    logic [W-1:0] a_out_01_nc, a_out_11_nc;
    logic [W-1:0] b_out_10_nc, b_out_11_nc;
    logic [W-1:0] c_out_01_unused, c_out_11_unused;

    logic [`AWIDTH-1:0] a_addr_01_nc, a_addr_11_nc;
    logic [`AWIDTH-1:0] b_addr_10_nc, b_addr_11_nc;
    logic [`AWIDTH-1:0] c_addr_00_nc, c_addr_01_nc, c_addr_10_nc, c_addr_11_nc;

    logic c_avail_01_nc, c_avail_11_nc;

    logic done_00_nc, done_01_nc, done_10_nc, done_11_nc;

    // -------------------------------------------------------------------------
    // Block status
    // -------------------------------------------------------------------------

    logic                      c_avail_00, c_avail_10;
    logic [`FP8_FLAGWIDTH-1:0] flags_00, flags_01, flags_10, flags_11;

    assign flags = flags_00 | flags_01 | flags_10 | flags_11;

    // -------------------------------------------------------------------------
    // C write control
    // -------------------------------------------------------------------------

    logic [3:0]         c_cols_written;  // Number of C columns written, 0..8
    logic [`AWIDTH-1:0] c_addr_8;        // Address of the next C column
    logic               c_write;

    assign c_write = c_avail_00 && (c_cols_written != 4'(FINAL));

    always_ff @(posedge clk) begin
        if (reset || !start_mat_mul) begin
            c_cols_written <= '0;
            c_addr_8       <= address_mat_c;
            done_mat_mul   <= 1'b0;
        end
        else begin
            if (c_write) begin
                c_cols_written <= c_cols_written + 1;
                c_addr_8       <= c_addr_8 + `AWIDTH'(address_stride_c);
            end

            // Assert done one cycle after the last column is written.
            if (c_write && (c_cols_written == 4'(FINAL - 1))) begin
                done_mat_mul <= 1'b1;
            end
        end
    end

    // C0 and C1 are written together, one column per cycle. Both block rows
    // latch on the same cycle, so a single counter controls both write paths.
    assign c_addr_0           = c_addr_8;
    assign c_addr_1           = c_addr_8;
    assign c_data_available_0 = c_write;
    assign c_data_available_1 = c_avail_10 &&
                                (c_cols_written != 4'(FINAL));

    // Right-column blocks feed C results to the left-column blocks,
    // which write the completed results to memory.
    assign c_01_to_00 = c_out_01_unused;
    assign c_11_to_10 = c_out_11_unused;

    // -------------------------------------------------------------------------
    // Block (0,0): top-left. A from A0, B from B0. Writes C0.
    // -------------------------------------------------------------------------

    matmul_4x4 u_mm_00 (
        .clk                         (clk),
        .reset                       (reset),
        .pe_reset                    (pe_reset),

        .start_mat_mul               (start_mat_mul),
        .done_mat_mul                (done_00_nc),

        .address_mat_a               (address_mat_a),
        .address_mat_b               (address_mat_b),
        .address_mat_c               (address_mat_c),
        .address_stride_a            (address_stride_a),
        .address_stride_b            (address_stride_b),
        .address_stride_c            (address_stride_c),

        .a_data                      (a_data[W-1:0]),           // A0
        .b_data                      (b_data[W-1:0]),           // B0
        .a_data_in                   ({W{1'b0}}),               // Left column: A from memory
        .b_data_in                   ({W{1'b0}}),               // Top row: B from memory
        .c_data_in                   (c_01_to_00),              // C from right block

        .c_data_out                  (c_data_out[W-1:0]),       // -> C0
        .a_data_out                  (a_00_to_01),
        .b_data_out                  (b_00_to_10),

        .a_addr                      (a_addr_0),
        .b_addr                      (b_addr_0),
        .c_addr                      (c_addr_00_nc),
        .c_data_available            (c_avail_00),

        .validity_mask_a_rows        (4'b1111),
        .validity_mask_a_cols_b_rows (4'b1111),
        .validity_mask_b_cols        (4'b1111),

        .final_mat_mul_size          (8'(FINAL)),
        .a_loc                       (8'd0),
        .b_loc                       (8'd0),

        .flags                       (flags_00)
    );

    // -------------------------------------------------------------------------
    // Block (0,1): top-right. A from block (0,0), B from B1.
    // -------------------------------------------------------------------------

    matmul_4x4 u_mm_01 (
        .clk                         (clk),
        .reset                       (reset),
        .pe_reset                    (pe_reset),

        .start_mat_mul               (start_mat_mul),
        .done_mat_mul                (done_01_nc),

        .address_mat_a               (address_mat_a),
        .address_mat_b               (address_mat_b),
        .address_mat_c               (address_mat_c),
        .address_stride_a            (address_stride_a),
        .address_stride_b            (address_stride_b),
        .address_stride_c            (address_stride_c),

        .a_data                      ({W{1'b0}}),               // A from left block
        .b_data                      (b_data[2*W-1:W]),         // B1
        .a_data_in                   (a_00_to_01),
        .b_data_in                   ({W{1'b0}}),               // Top row: B from memory
        .c_data_in                   ({W{1'b0}}),               // End of C chain

        .c_data_out                  (c_out_01_unused),         // -> block (0,0)
        .a_data_out                  (a_out_01_nc),
        .b_data_out                  (b_01_to_11),

        .a_addr                      (a_addr_01_nc),
        .b_addr                      (b_addr_1),
        .c_addr                      (c_addr_01_nc),
        .c_data_available            (c_avail_01_nc),

        .validity_mask_a_rows        (4'b1111),
        .validity_mask_a_cols_b_rows (4'b1111),
        .validity_mask_b_cols        (4'b1111),

        .final_mat_mul_size          (8'(FINAL)),
        .a_loc                       (8'd0),
        .b_loc                       (8'd1),

        .flags                       (flags_01)
    );

    // -------------------------------------------------------------------------
    // Block (1,0): bottom-left. A from A1, B from block (0,0). Writes C1.
    // -------------------------------------------------------------------------

    matmul_4x4 u_mm_10 (
        .clk                         (clk),
        .reset                       (reset),
        .pe_reset                    (pe_reset),

        .start_mat_mul               (start_mat_mul),
        .done_mat_mul                (done_10_nc),

        .address_mat_a               (address_mat_a),
        .address_mat_b               (address_mat_b),
        .address_mat_c               (address_mat_c),
        .address_stride_a            (address_stride_a),
        .address_stride_b            (address_stride_b),
        .address_stride_c            (address_stride_c),

        .a_data                      (a_data[2*W-1:W]),         // A1
        .b_data                      ({W{1'b0}}),               // B from upper block
        .a_data_in                   ({W{1'b0}}),               // Left column: A from memory
        .b_data_in                   (b_00_to_10),
        .c_data_in                   (c_11_to_10),              // C from right block

        .c_data_out                  (c_data_out[2*W-1:W]),     // -> C1
        .a_data_out                  (a_10_to_11),
        .b_data_out                  (b_out_10_nc),

        .a_addr                      (a_addr_1),
        .b_addr                      (b_addr_10_nc),
        .c_addr                      (c_addr_10_nc),
        .c_data_available            (c_avail_10),

        .validity_mask_a_rows        (4'b1111),
        .validity_mask_a_cols_b_rows (4'b1111),
        .validity_mask_b_cols        (4'b1111),

        .final_mat_mul_size          (8'(FINAL)),
        .a_loc                       (8'd1),
        .b_loc                       (8'd0),

        .flags                       (flags_10)
    );

    // -------------------------------------------------------------------------
    // Block (1,1): bottom-right. A from block (1,0), B from block (0,1).
    // -------------------------------------------------------------------------

    matmul_4x4 u_mm_11 (
        .clk                         (clk),
        .reset                       (reset),
        .pe_reset                    (pe_reset),

        .start_mat_mul               (start_mat_mul),
        .done_mat_mul                (done_11_nc),

        .address_mat_a               (address_mat_a),
        .address_mat_b               (address_mat_b),
        .address_mat_c               (address_mat_c),
        .address_stride_a            (address_stride_a),
        .address_stride_b            (address_stride_b),
        .address_stride_c            (address_stride_c),

        .a_data                      ({W{1'b0}}),
        .b_data                      ({W{1'b0}}),
        .a_data_in                   (a_10_to_11),
        .b_data_in                   (b_01_to_11),
        .c_data_in                   ({W{1'b0}}),

        .c_data_out                  (c_out_11_unused),         // -> block (1,0)
        .a_data_out                  (a_out_11_nc),
        .b_data_out                  (b_out_11_nc),

        .a_addr                      (a_addr_11_nc),
        .b_addr                      (b_addr_11_nc),
        .c_addr                      (c_addr_11_nc),
        .c_data_available            (c_avail_11_nc),

        .validity_mask_a_rows        (4'b1111),
        .validity_mask_a_cols_b_rows (4'b1111),
        .validity_mask_b_cols        (4'b1111),

        .final_mat_mul_size          (8'(FINAL)),
        .a_loc                       (8'd1),
        .b_loc                       (8'd1),

        .flags                       (flags_11)
    );

endmodule
