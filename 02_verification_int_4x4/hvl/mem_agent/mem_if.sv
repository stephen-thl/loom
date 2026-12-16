// -----------------------------------------------------------------------------
// mem_if: one memory port of the matmul (used for A, B and C)
// -----------------------------------------------------------------------------
// The same interface is instantiated three times in the testbench:
//   A (read) : addr = a_addr, data = a_data (TB drives),     enable = a_mem_access
//   B (read) : addr = b_addr, data = b_data (TB drives),     enable = b_mem_access
//   C (write): addr = c_addr, data = c_data_out (DUT drives), enable = c_data_available
// The DUT is the master on all three: it drives addr and enable.
// Who drives data depends on the direction, so only a READ agent ever writes
// to `data`.
// -----------------------------------------------------------------------------

`include "mem_defines.svh"

interface mem_if (input logic clk, input logic rst_n);
    logic [`MEM_AWIDTH-1:0] addr;
    logic [`MEM_DWIDTH-1:0] data;
    logic                   enable;
endinterface: mem_if
