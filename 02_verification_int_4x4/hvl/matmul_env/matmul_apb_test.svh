// -----------------------------------------------------------------------------
// matmul_apb_test: APB test, one matmul_apb_seq per job (ENV apb / sva)
// -----------------------------------------------------------------------------
// Based on apb_vip/tb/apb_test.svh. Builds the env, configures the APB master
// agent and runs one matmul_apb_seq per job.
//
// Handshake with the testbench module (which loads A/B and checks C),
// through global uvm_events:
//   TB  : load A/B          -> trigger "mem_loaded"
//   test: run matmul_apb_seq -> trigger "seq_done"
//   TB  : check C           -> (next job) ... after the last job "tb_done"
//
// Debug plusargs handled here:
//   +PRINT_TOPOLOGY  uvm_top.print_topology()
//   +PRINT_ENV       env.print()
//   +PRINT_CONFIG    uvm_top.print_config(1)  (config/resource db contents)
//   +TRACE_PHASE     phase trace     (= +UVM_PHASE_TRACE; Verilator only,
//                    with VCS use +UVM_PHASE_TRACE)
//   +TRACE_OBJECTION objection trace (= +UVM_OBJECTION_TRACE)
//   (+TRACE_CONFIG_DB is handled in matmul_uvm_tb.sv, before run_test)
// The +TRACE_* versions exist because the no-DPI UVM used with Verilator
// cannot read the +UVM_*_TRACE switches from the command line.
// -----------------------------------------------------------------------------

class matmul_apb_test extends uvm_test;

    `uvm_component_utils(matmul_apb_test)

    matmul_apb_env    env;
    apb_master_config m_apb_master_config;
    matmul_apb_seq    seq;

    int num_jobs = NUM_JOBS;

    function new(string name = "matmul_apb_test", uvm_component parent = null);
        super.new(name, parent);

        // m_phase_trace is a protected member of uvm_phase: Verilator's packed
        // UVM lets us set it, VCS does not (Error-[SV-ICVA]). VCS can use the
        // standard +UVM_PHASE_TRACE instead, so this is Verilator only.
`ifdef VERILATOR
        if ($test$plusargs("TRACE_PHASE")) begin
            uvm_phase::m_phase_trace = 1;
        end
`endif
    endfunction

    // Called at the start of every phase: turn on tracing for that phase's
    // objection (raise/drop messages)
    virtual function void phase_started(uvm_phase phase);
        uvm_objection obj;

        super.phase_started(phase);

        if ($test$plusargs("TRACE_OBJECTION")) begin
            obj = phase.get_objection();
            if (obj != null) begin
                void'(obj.trace_mode(1));
            end
        end
    endfunction

    virtual function void build_phase(uvm_phase phase);
        super.build_phase(phase);

        // Active master agent; the agent looks it up with get(this, "*", ...)
        m_apb_master_config = apb_master_config::type_id::create("m_apb_master_config");
        m_apb_master_config.is_active = UVM_ACTIVE;
        uvm_config_db#(apb_master_config)::set(this, "env.*", "apb_master_config",
                                               m_apb_master_config);

        // Number of jobs, set by the testbench module
        if (!uvm_config_db#(int)::get(this, "", "num_jobs", num_jobs)) begin
            `uvm_info(get_type_name(),
                      $sformatf("num_jobs not set, using %0d", num_jobs), UVM_LOW)
        end

        env = matmul_apb_env::type_id::create("env", this);
    endfunction

    virtual function void end_of_elaboration_phase(uvm_phase phase);
        super.end_of_elaboration_phase(phase);

        if ($test$plusargs("PRINT_TOPOLOGY")) begin
            uvm_top.print_topology();
        end

        if ($test$plusargs("PRINT_ENV")) begin
            `uvm_info(get_type_name(), "env.print():", UVM_NONE)
            env.print();
        end

        if ($test$plusargs("PRINT_CONFIG")) begin
            uvm_top.print_config(1);
        end
    endfunction

    virtual task run_phase(uvm_phase phase);
        uvm_event ev_mem_loaded;
        uvm_event ev_seq_done;
        uvm_event ev_tb_done;

        ev_mem_loaded = uvm_event_pool::get_global("mem_loaded");
        ev_seq_done   = uvm_event_pool::get_global("seq_done");
        ev_tb_done    = uvm_event_pool::get_global("tb_done");

        phase.raise_objection(this, "matmul_apb_test: running jobs");

        for (int job = 1; job <= num_jobs; job++) begin
            // Wait until the testbench has loaded matrices A and B
            ev_mem_loaded.wait_trigger();

            seq = matmul_apb_seq::type_id::create($sformatf("job%0d_seq", job));
            seq.job_id = job;
            seq.start(env.master_agent.m_sequencer);

            // Let the testbench check matrix C
            ev_seq_done.trigger();
        end

        // Wait for the last C check before ending the test
        ev_tb_done.wait_trigger();

        phase.drop_objection(this, "matmul_apb_test: all jobs done");
    endtask

endclass
