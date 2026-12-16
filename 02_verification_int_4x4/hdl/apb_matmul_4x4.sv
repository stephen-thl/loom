`timescale 1ns/1ps

`include "apb_defs.svh"

// -----------------------------------------------------------------------------
// apb_matmul_4x4: APB slave + integer 4x4 matmul, no RAMs (ENV mem)
// -----------------------------------------------------------------------------
// Same design as apb_matmul_4x4_with_ram, except that the three RAMs are removed and
// the raw memory interfaces of the matmul are ports of this module. In the
// testbench, a UVM memory slave agent sits on each interface and plays the
// role of the RAM.
//
// Four interfaces:
//   APB      : PCLK, PRESETn, PADDR, PWRITE, PSEL, PENABLE, PWDATA, PRDATA, PREADY
//   Matrix A : a_addr, a_data, a_mem_access (read;  a_mem_access = read enable)
//   Matrix B : b_addr, b_data, b_mem_access (read;  b_mem_access = read enable)
//   Matrix C : c_addr, c_data_out, c_data_available (write; c_data_available = write enable)
//
// Memory timing the agents must reproduce (from the RAM this replaces):
//   Read : the matmul drives addr and enable together after a clock edge.
//          The RAM returned mem[addr] after the NEXT edge (one-cycle read
//          latency). The matmul expects data exactly then and cannot stall.
//   Write: at a clock edge where enable is high, mem[addr] <= data.
// All memory ports run on PCLK.
// -----------------------------------------------------------------------------

module apb_matmul_4x4 (
    // APB interface
    input  logic                               PCLK,
    input  logic                               PRESETn,
    input  logic [`APB_ADDRWIDTH-1:0]          PADDR,
    input  logic                               PWRITE,
    input  logic                               PSEL,
    input  logic                               PENABLE,
    input  logic [`APB_DATAWIDTH-1:0]          PWDATA,
    output logic [`APB_DATAWIDTH-1:0]          PRDATA,
    output logic                               PREADY,

    // Matrix A memory interface (read)
    output logic [`AWIDTH-1:0]                 a_addr,
    input  logic [`MAT_MUL_SIZE*`DWIDTH-1:0]   a_data,
    output logic                               a_mem_access,

    // Matrix B memory interface (read)
    output logic [`AWIDTH-1:0]                 b_addr,
    input  logic [`MAT_MUL_SIZE*`DWIDTH-1:0]   b_data,
    output logic                               b_mem_access,

    // Matrix C memory interface (write)
    output logic [`AWIDTH-1:0]                 c_addr,
    output logic [`MAT_MUL_SIZE*`DWIDTH-1:0]   c_data_out,
    output logic                               c_data_available
);

    // -------------------------------------------------------------------------
    // Signals between the APB slave and the matmul core
    // -------------------------------------------------------------------------

    logic                         start;
    logic                         pe_resetn;
    logic                         done;
    logic [`FP8_FLAGWIDTH-1:0]    flags;   // always 0: the integer MAC has no flags
    logic [`MAT_ADDRWIDTH-1:0]    address_mat_a, address_mat_b, address_mat_c;
    logic [`MAT_STRIDEWIDTH-1:0]  address_stride_a, address_stride_b, address_stride_c;

    // -------------------------------------------------------------------------
    // Internal reset signals
    // -------------------------------------------------------------------------
    // The matmul uses active-high resets; APB uses active-low.
    // -------------------------------------------------------------------------

    logic reset;
    logic pe_reset;

    assign reset    = ~PRESETn;
    assign pe_reset = ~pe_resetn;

    // -------------------------------------------------------------------------
    // Unconnected matrix multiplication ports
    // -------------------------------------------------------------------------
    // Only needed when several 4x4 blocks are tiled together.
    // -------------------------------------------------------------------------

    logic [`MAT_MUL_SIZE*`DWIDTH-1:0] a_data_out_nc;
    logic [`MAT_MUL_SIZE*`DWIDTH-1:0] b_data_out_nc;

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
    // 4x4 systolic matmul, memory ports wired straight to the top level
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
        .a_data                      (a_data),
        .b_data                      (b_data),
        .a_data_in                   ('0),
        .b_data_in                   ('0),
        .c_data_in                   ('0),
        .c_data_out                  (c_data_out),
        .a_data_out                  (a_data_out_nc),
        .b_data_out                  (b_data_out_nc),
        .a_addr                      (a_addr),
        .b_addr                      (b_addr),
        .c_addr                      (c_addr),
        .c_data_available            (c_data_available),
        .a_mem_access                (a_mem_access),
        .b_mem_access                (b_mem_access),
        .validity_mask_a_rows        ({`MAT_MUL_SIZE{1'b1}}),
        .validity_mask_a_cols_b_rows ({`MAT_MUL_SIZE{1'b1}}),
        .validity_mask_b_cols        ({`MAT_MUL_SIZE{1'b1}}),
        .final_mat_mul_size          (8'(`MAT_MUL_SIZE)),
        .a_loc                       (8'd0),
        .b_loc                       (8'd0),
        .flags                       (flags)
    );

endmodule
