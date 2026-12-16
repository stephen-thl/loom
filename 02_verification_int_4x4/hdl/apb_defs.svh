// -----------------------------------------------------------------------------
// apb_defs.svh: APB bus widths and register map of apb_slave
// -----------------------------------------------------------------------------
// The APB macros use their own APB_ prefix so they cannot clash with the
// core macros in matmul_defs.svh.
// -----------------------------------------------------------------------------

`ifndef APB_DEFS_SVH
`define APB_DEFS_SVH

`include "matmul_defs.svh"

// -----------------------------------------------------------------------------
// Bus widths
// -----------------------------------------------------------------------------

`define APB_ADDRWIDTH       8                   // 256 byte addresses
`define APB_DATAWIDTH       16                  // 16-bit registers

// Matrix multiplier configuration widths (from matmul_defs.svh)
`define MAT_ADDRWIDTH       `AWIDTH             // RAM address width
`define MAT_STRIDEWIDTH     `ADDR_STRIDE_WIDTH  // address stride width

// -----------------------------------------------------------------------------
// Register map
// -----------------------------------------------------------------------------
// Control registers, written by the CPU
`define REG_STRT_ADDR       8'h00   // W   bit 0 = 1 starts a multiplication
`define REG_MAT_A_ADDR      8'h02   // R/W matrix A base address
`define REG_MAT_B_ADDR      8'h04   // R/W matrix B base address
`define REG_MAT_C_ADDR      8'h06   // R/W matrix C base address
`define REG_STRIDE_A_ADDR   8'h08   // R/W matrix A address stride
`define REG_STRIDE_B_ADDR   8'h0A   // R/W matrix B address stride
`define REG_STRIDE_C_ADDR   8'h0C   // R/W matrix C address stride

// Status registers, read by the CPU
`define REG_DONE_ADDR       8'h0E   // R   bit 0 = multiplication complete
`define REG_FLAGS_ADDR      8'h10   // R   bits [3:0] = exception flags (always 0)

`endif // APB_DEFS_SVH
