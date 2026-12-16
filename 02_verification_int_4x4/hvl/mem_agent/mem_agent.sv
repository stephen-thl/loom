// -----------------------------------------------------------------------------
// mem_agent: memory slave agent (sequencer + driver, no monitor)
// -----------------------------------------------------------------------------
// The agent's parameter "mode" (READ for A and B, WRITE for C) comes from
// uvm_config_db, set by the test for each agent; the agent passes it to its
// driver. The virtual interface ("vif") is set by the testbench top and read by
// the driver itself. The memory model is an array inside the driver.
// -----------------------------------------------------------------------------

class mem_agent extends uvm_agent;
    `uvm_component_utils(mem_agent)

    mem_mode_e    mode;

    mem_sequencer sqr;
    mem_driver    drv;

    function new(string name, uvm_component parent);
        super.new(name, parent);
    endfunction: new

    function void build_phase(uvm_phase phase);
        super.build_phase(phase);

        if (!uvm_config_db #(mem_mode_e)::get(this, "", "mode", mode)) begin
            `uvm_fatal("NOMODE", "no mode (READ/WRITE) set for this agent")
        end

        sqr = mem_sequencer::type_id::create("sqr", this);
        drv = mem_driver::type_id::create("drv", this);
        drv.mode = mode;

        `uvm_info(get_type_name(), $sformatf("configured as %s", mode.name()), UVM_LOW)
    endfunction: build_phase

    function void connect_phase(uvm_phase phase);
        super.connect_phase(phase);
        drv.seq_item_port.connect(sqr.seq_item_export);
    endfunction: connect_phase
endclass: mem_agent
