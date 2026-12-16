// -----------------------------------------------------------------------------
// matmul_defs.svh: shared macros of the integer systolic matrix multiplier
// -----------------------------------------------------------------------------
// Every RTL and testbench file that needs these macros includes this header.
// The include guard keeps repeated includes from redefining them and makes
// the result independent of compile order.
// -----------------------------------------------------------------------------

`ifndef MATMUL_DEFS_SVH
`define MATMUL_DEFS_SVH

// -----------------------------------------------------------------------------
// Data and memory
// -----------------------------------------------------------------------------

`define DWIDTH              8       // one 8-bit integer element
`define AWIDTH              10      // RAM address width
`define MEM_SIZE            1024    // RAM depth (words)
`define ADDR_STRIDE_WIDTH   8       // address stride register width

// -----------------------------------------------------------------------------
// 4x4 systolic block
// -----------------------------------------------------------------------------

`define MAT_MUL_SIZE        4
`define MASK_WIDTH          4
`define LOG2_MAT_MUL_SIZE   2
`define BB_MAT_MUL_SIZE     `MAT_MUL_SIZE

// -----------------------------------------------------------------------------
// Timing parameters of the baseline design
// -----------------------------------------------------------------------------

`define NUM_CYCLES_IN_MAC   3
`define MEM_ACCESS_LATENCY  1

// -----------------------------------------------------------------------------
// Exception flags: {overflow, underflow, invalid, inexact}
// -----------------------------------------------------------------------------
// Kept from the FP8 design so the APB FLAGS register has the same width. The
// integer MAC has no exceptions, so the flags are always 0 here.
// -----------------------------------------------------------------------------

`define FP8_FLAGWIDTH       4

`endif // MATMUL_DEFS_SVH
