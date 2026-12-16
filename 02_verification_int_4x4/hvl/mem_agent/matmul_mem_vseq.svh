// -----------------------------------------------------------------------------
// matmul_mem_vseq: virtual sequence over the APB and memory agents
// -----------------------------------------------------------------------------
// Runs the sequences of all four agents for one matmul job.
//
// A virtual sequence does not drive items itself; it starts other sequences on
// other agents' sequencers. The test sets the four sequencer handles below
// before calling start(null).
//
// Order:
//   1. Start the three memory sequences in a fork ... join_none. They loop
//      forever (a memory must always be ready to answer the DUT), so we do not
//      wait for them. Starting them first guarantees the memories are ready
//      before the matmul starts reading.
//   2. Run ENV apb's APB sequence (matmul_apb_seq): write the CSRs, write
//      START, poll DONE, read FLAGS. It is finite: it ends once DONE reads 1.
//   When this body() returns, the job is done. The forever memory sequences
//   are stopped when the test drops its objection and the run phase ends.
// -----------------------------------------------------------------------------

class matmul_mem_vseq extends uvm_sequence;

    `uvm_object_utils(matmul_mem_vseq)

    // Sequencers of the four agents (set by the test)
    apb_master_sequencer apb_sqr;
    mem_sequencer        a_sqr;
    mem_sequencer        b_sqr;
    mem_sequencer        c_sqr;

    function new(string name = "matmul_mem_vseq");
        super.new(name);
    endfunction

    virtual task body();
        mem_seq        a_seq;
        mem_seq        b_seq;
        mem_seq        c_seq;
        matmul_apb_seq apb_seq;

        a_seq   = mem_seq::type_id::create("a_seq");
        b_seq   = mem_seq::type_id::create("b_seq");
        c_seq   = mem_seq::type_id::create("c_seq");
        apb_seq = matmul_apb_seq::type_id::create("apb_seq");

        // 1. Memory sequences: forever, so do not wait for them
        fork
            a_seq.start(a_sqr);
            b_seq.start(b_sqr);
            c_seq.start(c_sqr);
        join_none

        // 2. APB sequence from ENV apb: configure, START, poll DONE
        apb_seq.start(apb_sqr);
    endtask

endclass
