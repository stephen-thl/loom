// -----------------------------------------------------------------------------
// mem_seq_item: one memory access
// -----------------------------------------------------------------------------
// The DUT decides every access (it is the master), so the sequence sends empty
// items and the driver fills in what actually happened. The filled-in item is
// only used for printing.
// -----------------------------------------------------------------------------

class mem_seq_item extends uvm_sequence_item;
    bit [`MEM_AWIDTH-1:0] addr;
    bit [`MEM_DWIDTH-1:0] data;
    mem_mode_e            dir;   // READ or WRITE

    `uvm_object_utils_begin(mem_seq_item)
        `uvm_field_int (addr, UVM_ALL_ON)
        `uvm_field_int (data, UVM_ALL_ON)
        `uvm_field_enum(mem_mode_e, dir, UVM_ALL_ON)
    `uvm_object_utils_end

    function new(string name = "mem_seq_item");
        super.new(name);
    endfunction: new
endclass: mem_seq_item
