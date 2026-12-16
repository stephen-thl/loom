// -----------------------------------------------------------------------------
// mem_driver: plays the RAM on one memory interface
// -----------------------------------------------------------------------------
// READ mode : when the DUT reads, drive mem[addr] onto data one cycle later.
// WRITE mode: when the DUT writes, store data at mem[addr].
//
// Timing (same as the RAM this replaces, see apb_matmul_4x4.sv):
//   The DUT changes addr/enable/data just after a clock edge. At the next edge
//   the RAM acted on those values. So at every posedge we look at the values
//   from just before the edge, and for a read we drive data with <=, which the
//   DUT then sees at the following edge (one-cycle read latency).
//
// Two differences from the usual driver pseudocode, both needed:
//   1. We wake on every posedge clk, not on posedge enable. enable stays high
//      for 4 cycles in a row (one per matrix row/column); waking on its rising
//      edge would serve only the first of the 4 accesses.
//   2. We copy enable/addr/data into local variables BEFORE get_next_item().
//      get_next_item() returns only after the DUT's flip-flops have updated for
//      this edge (the sequencer waits for the nonblocking-assignment region),
//      so reading vif.addr after it gives the NEXT address, not this one.
// -----------------------------------------------------------------------------

class mem_driver extends uvm_driver #(mem_seq_item);
    `uvm_component_utils(mem_driver)

    virtual mem_if vif;
    mem_mode_e     mode;    // READ or WRITE, set by mem_agent from uvm_config_db

    // The memory model: one 32-bit word per address. Only addresses that were
    // written exist. The test reaches it through a handle
    // (env.<agent>.drv.mem): it loads A and B before the run and reads C after.
    bit [`MEM_DWIDTH-1:0] mem [bit [`MEM_AWIDTH-1:0]];

    function new(string name, uvm_component parent);
        super.new(name, parent);
    endfunction: new

    function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        if (!uvm_config_db #(virtual mem_if)::get(this, "", "vif", vif)) begin
            `uvm_fatal("NOVIF", "no virtual mem_if set for this driver")
        end
    endfunction: build_phase

    task run_phase(uvm_phase phase);
        super.run_phase(phase);
        init_signals();
        wait_for_reset();
        get_and_drive();
    endtask: run_phase

    // Only a READ agent drives data. On a WRITE interface the DUT drives data.
    task init_signals();
        if (mode == READ) begin
            vif.data <= '0;
        end
    endtask: init_signals

    task wait_for_reset();
        wait (vif.rst_n === 1'b1);
    endtask: wait_for_reset

    task get_and_drive();
        mem_seq_item            tr;
        logic                   en;
        logic [`MEM_AWIDTH-1:0] addr;
        logic [`MEM_DWIDTH-1:0] wdata;

        forever begin
            @(posedge vif.clk);

            // Values from just before this edge (see difference 2 above).
            en    = vif.enable;
            addr  = vif.addr;
            wdata = vif.data;

            if (en !== 1'b1) begin
                continue;
            end

            seq_item_port.get_next_item(tr);

            if (mode == WRITE) begin
                mem[addr] = wdata;
                tr.data   = wdata;
            end
            else begin
                // An address that was never loaded reads as 0, like a cleared RAM.
                tr.data   = mem.exists(addr) ? mem[addr] : '0;
                vif.data <= tr.data;
            end
            tr.addr = addr;
            tr.dir  = mode;

            `uvm_info(get_type_name(),
                      $sformatf("%s addr=%0d data=%h", mode.name(), tr.addr, tr.data),
                      UVM_HIGH)

            seq_item_port.item_done();
        end
    endtask: get_and_drive
endclass: mem_driver
