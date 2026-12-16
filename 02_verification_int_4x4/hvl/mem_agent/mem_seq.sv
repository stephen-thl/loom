// -----------------------------------------------------------------------------
// mem_seq: slave sequence that is always ready to answer the DUT
// -----------------------------------------------------------------------------
// A memory never starts anything; it only answers when the DUT accesses it, and
// it must answer in the same cycle (the systolic array cannot stall). So this
// sequence loops forever, always holding an item ready. finish_item() returns
// when the driver calls item_done(), i.e. after one access; then the next item
// is offered. It never ends, so the test must start it in a fork and stop
// waiting on it.
// -----------------------------------------------------------------------------

class mem_seq extends uvm_sequence #(mem_seq_item);
    `uvm_object_utils(mem_seq)

    function new(string name = "mem_seq");
        super.new(name);
    endfunction: new

    task body();
        mem_seq_item tr;
        forever begin
            tr = mem_seq_item::type_id::create("tr", , get_full_name());
            start_item(tr);
            finish_item(tr);
        end
    endtask: body
endclass: mem_seq
