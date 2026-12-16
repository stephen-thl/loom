// -----------------------------------------------------------------------------
// matmul_mem_test: self-checking test of ENV mem
// -----------------------------------------------------------------------------
//   build_phase     : configure the agents (APB master config, memory modes),
//                     create the env, randomize A and B, compute expected C.
//   configure_phase : load A and B into the memory models of a_agent and
//                     b_agent, through handles (env.a_agent.drv.mem).
//   run_phase       : start the virtual sequence, then compare the memory
//                     model of c_agent (what the DUT wrote) with expected C.
//
// configure_phase and run_phase run in parallel in UVM, but the APB driver
// waits for reset to be released (50 ns) before its first transfer, and the
// memories are loaded at time 0, so A and B are in place before START.
// -----------------------------------------------------------------------------

class matmul_mem_test extends uvm_test;

    `uvm_component_utils(matmul_mem_test)

    localparam int N = 4;   // matrix size

    matmul_mem_env    env;
    apb_master_config m_apb_master_config;

    // The three matrices. A and B are random; C is what we expect the DUT to
    // write. All 8 bits wide: the DUT's MAC is 8-bit, so products and sums
    // wrap modulo 256, and expected C must wrap the same way.
    bit [7:0] mat_a [N][N];
    bit [7:0] mat_b [N][N];
    bit [7:0] exp_c [N][N];

    function new(string name = "matmul_mem_test", uvm_component parent = null);
        super.new(name, parent);
    endfunction

    virtual function void build_phase(uvm_phase phase);
        super.build_phase(phase);

        // APB master agent: active, same as ENV apb
        m_apb_master_config = apb_master_config::type_id::create("m_apb_master_config");
        m_apb_master_config.is_active = UVM_ACTIVE;
        uvm_config_db#(apb_master_config)::set(this, "env.*", "apb_master_config",
                                               m_apb_master_config);

        // Memory agents: the mode is the agent's parameter
        uvm_config_db#(mem_mode_e)::set(this, "env.a_agent", "mode", READ);
        uvm_config_db#(mem_mode_e)::set(this, "env.b_agent", "mode", READ);
        uvm_config_db#(mem_mode_e)::set(this, "env.c_agent", "mode", WRITE);

        env = matmul_mem_env::type_id::create("env", this);

        // Random A and B, expected C = A x B (8-bit)
        foreach (mat_a[i, j]) begin
            mat_a[i][j] = 8'($urandom);
        end
        foreach (mat_b[i, j]) begin
            mat_b[i][j] = 8'($urandom);
        end
        foreach (exp_c[i, j]) begin
            exp_c[i][j] = '0;
            for (int k = 0; k < N; k++) begin
                exp_c[i][j] += mat_a[i][k] * mat_b[k][j];
            end
        end
    endfunction

    // Load the memory models. One 32-bit word holds 4 matrix elements:
    //   A: word k = column k of A (byte i = A[i][k])
    //   B: word k = row k of B    (byte i = B[k][i])
    // Base addresses are the ones ENV apb's APB sequence writes into the CSRs.
    virtual task configure_phase(uvm_phase phase);
        bit [31:0] word_a, word_b;

        for (int k = 0; k < N; k++) begin
            for (int i = 0; i < N; i++) begin
                word_a[8*i +: 8] = mat_a[i][k];
                word_b[8*i +: 8] = mat_b[k][i];
            end
            env.a_agent.drv.mem[A_BASE + k] = word_a;
            env.b_agent.drv.mem[B_BASE + k] = word_b;
        end

        print_matrix("A", mat_a);
        print_matrix("B", mat_b);
        print_matrix("Expected C", exp_c);
    endtask

    virtual task run_phase(uvm_phase phase);
        matmul_mem_vseq vseq;

        phase.raise_objection(this, "matmul_mem_test: running one job");

        vseq         = matmul_mem_vseq::type_id::create("vseq");
        vseq.apb_sqr = env.master_agent.m_sequencer;
        vseq.a_sqr   = env.a_agent.sqr;
        vseq.b_sqr   = env.b_agent.sqr;
        vseq.c_sqr   = env.c_agent.sqr;
        vseq.start(null);

        // DONE has been read as 1; a few more cycles before reading C
        repeat (5) @(posedge env.c_agent.drv.vif.clk);

        check_c();

        phase.drop_objection(this, "matmul_mem_test: done");
    endtask

    // Compare the C memory model with expected C.
    //   C: word k = column k of C (byte i = C[i][k])
    function void check_c();
        int        errors = 0;
        bit [31:0] got;
        bit [31:0] exp;

        for (int k = 0; k < N; k++) begin
            for (int i = 0; i < N; i++) begin
                exp[8*i +: 8] = exp_c[i][k];
            end

            if (!env.c_agent.drv.mem.exists(C_BASE + k)) begin
                `uvm_error(get_type_name(),
                           $sformatf("C column %0d: DUT never wrote address 0x%03h", k, C_BASE + k))
                errors++;
                continue;
            end

            got = env.c_agent.drv.mem[C_BASE + k];
            if (got !== exp) begin
                `uvm_error(get_type_name(),
                           $sformatf("C column %0d: expected=%08h got=%08h", k, exp, got))
                errors++;
            end
            else begin
                `uvm_info(get_type_name(),
                          $sformatf("C column %0d: %08h matches", k, got), UVM_LOW)
            end
        end

        if (errors == 0) begin
            `uvm_info(get_type_name(), "MEMORY AGENT TEST PASSED", UVM_NONE)
        end
        else begin
            `uvm_error(get_type_name(),
                       $sformatf("MEMORY AGENT TEST FAILED: %0d of %0d columns wrong", errors, N))
        end
    endfunction

    function void print_matrix(string label, bit [7:0] m [N][N]);
        string s = {label, " ="};
        for (int i = 0; i < N; i++) begin
            s = {s, $sformatf("\n  %02h %02h %02h %02h", m[i][0], m[i][1], m[i][2], m[i][3])};
        end
        `uvm_info(get_type_name(), s, UVM_LOW)
    endfunction

endclass
