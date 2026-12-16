// -----------------------------------------------------------------------------
// mem_pkg: everything for the memory slave agent
// -----------------------------------------------------------------------------

`include "mem_defines.svh"

package mem_pkg;
    import uvm_pkg::*;
    `include "uvm_macros.svh"

    // The agent's parameter: does this memory get read or written by the DUT?
    typedef enum bit {READ, WRITE} mem_mode_e;

    `include "mem_seq_item.sv"
    `include "mem_sequencer.sv"
    `include "mem_seq.sv"
    `include "mem_driver.sv"
    `include "mem_agent.sv"
endpackage: mem_pkg
