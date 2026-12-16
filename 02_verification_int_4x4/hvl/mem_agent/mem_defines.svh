// -----------------------------------------------------------------------------
// mem_defines.svh: widths shared by the memory interface and the memory agent
// -----------------------------------------------------------------------------
// Must match the DUT: matmul_4x4.sv uses `AWIDTH = 10 address bits and memory words
// of `MAT_MUL_SIZE * `DWIDTH = 4 * 8 = 32 bits (four 8-bit matrix elements).
// -----------------------------------------------------------------------------

`ifndef MEM_DEFINES_SVH
`define MEM_DEFINES_SVH

`define MEM_AWIDTH 10
`define MEM_DWIDTH 32

`endif
