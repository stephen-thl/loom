`timescale 1ns/1ps

`include "matmul_defs.svh"

// -----------------------------------------------------------------------------
// ram: dual-port RAM used by every matmul wrapper
// -----------------------------------------------------------------------------
// Same as the integer baseline, in SystemVerilog syntax. 1024 words x 32 bits
// (4 8-bit values per word); synchronous read and write on both ports.
// -----------------------------------------------------------------------------

module ram (
    // Port 0
    input  logic [`AWIDTH-1:0]             addr0,
    input  logic [`MASK_WIDTH*`DWIDTH-1:0] d0,
    input  logic [`MASK_WIDTH-1:0]         we0,
    output logic [`MASK_WIDTH*`DWIDTH-1:0] q0,

    // Port 1
    input  logic [`AWIDTH-1:0]             addr1,
    input  logic [`MASK_WIDTH*`DWIDTH-1:0] d1,
    input  logic [`MASK_WIDTH-1:0]         we1,
    output logic [`MASK_WIDTH*`DWIDTH-1:0] q1,

    // Clock
    input  logic                           clk
);

    // -------------------------------------------------------------------------
    // Memory array
    // -------------------------------------------------------------------------
    // Both ports write the same array. always_ff allows only one driver per
    // variable, so the two ports below use plain always blocks.
    // -------------------------------------------------------------------------

    logic [`MASK_WIDTH*`DWIDTH-1:0] ram [0:`MEM_SIZE-1];

    // -------------------------------------------------------------------------
    // Port 0
    // -------------------------------------------------------------------------

    always @(posedge clk) begin
        if (|we0) begin
            ram[addr0] <= d0;
        end
        q0 <= ram[addr0];
    end

    // -------------------------------------------------------------------------
    // Port 1
    // -------------------------------------------------------------------------

    always @(posedge clk) begin
        if (|we1) begin
            ram[addr1] <= d1;
        end
        q1 <= ram[addr1];
    end

endmodule
