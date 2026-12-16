// -----------------------------------------------------------------------------
// matmul_apb_env: environment with the APB master agent
// -----------------------------------------------------------------------------
// Based on apb_vip/tb/apb_env.svh, but it only
// holds the APB master agent: the APB slave is the DUT itself.
// -----------------------------------------------------------------------------

class matmul_apb_env extends uvm_env;

    `uvm_component_utils(matmul_apb_env)

    apb_master_agent master_agent;

    virtual apb_if vif;

    function new(string name = "matmul_apb_env", uvm_component parent = null);
        super.new(name, parent);
    endfunction

    virtual function void build_phase(uvm_phase phase);
        super.build_phase(phase);

        master_agent = apb_master_agent::type_id::create("master_agent", this);

        if (!uvm_config_db#(virtual apb_if)::get(this, "", "apb_vif", vif)) begin
            `uvm_fatal(get_full_name(), "No virtual interface specified for env")
        end
    endfunction

endclass
