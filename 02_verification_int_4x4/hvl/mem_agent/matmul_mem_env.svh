// -----------------------------------------------------------------------------
// matmul_mem_env: APB agent + three memory slave agents (ENV mem)
// -----------------------------------------------------------------------------
// Four agents, one per DUT interface.
//   master_agent : APB master agent from the APB VIP (same as ENV apb)
//   a_agent      : memory slave agent playing RAM A (READ)
//   b_agent      : memory slave agent playing RAM B (READ)
//   c_agent      : memory slave agent playing RAM C (WRITE)
// The READ/WRITE mode of each memory agent is set by the test through
// uvm_config_db; the env only creates the agents.
// -----------------------------------------------------------------------------

class matmul_mem_env extends uvm_env;

    `uvm_component_utils(matmul_mem_env)

    apb_master_agent master_agent;
    mem_agent        a_agent;
    mem_agent        b_agent;
    mem_agent        c_agent;

    function new(string name = "matmul_mem_env", uvm_component parent = null);
        super.new(name, parent);
    endfunction

    virtual function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        master_agent = apb_master_agent::type_id::create("master_agent", this);
        a_agent      = mem_agent::type_id::create("a_agent", this);
        b_agent      = mem_agent::type_id::create("b_agent", this);
        c_agent      = mem_agent::type_id::create("c_agent", this);
    endfunction

endclass
