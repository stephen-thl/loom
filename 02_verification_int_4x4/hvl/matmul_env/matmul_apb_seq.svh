// -----------------------------------------------------------------------------
// matmul_apb_seq: one matrix multiplication job over APB
// -----------------------------------------------------------------------------
// Steps:
//   1. write A/B/C base addresses and strides
//   2. write START = 1
//   3. poll DONE until it reads 1 (with a timeout)
//   4. read FLAGS (integer PEs tie FLAGS to 0)
// Every APB transaction is reported with `uvm_info.
// -----------------------------------------------------------------------------

class matmul_apb_seq extends uvm_sequence #(apb_master_seq_item);

    `uvm_object_utils(matmul_apb_seq)

    // Job settings (the test may override them before start())
    int unsigned job_id    = 1;
    bit [9:0]    a_base    = A_BASE;
    bit [9:0]    b_base    = B_BASE;
    bit [9:0]    c_base    = C_BASE;
    bit [7:0]    a_stride  = 8'h01;
    bit [7:0]    b_stride  = 8'h01;
    bit [7:0]    c_stride  = 8'h01;
    int unsigned max_polls = 100;

    // +PRINT_ITEM: call .print() on every transaction object
    bit print_items;

    function new(string name = "matmul_apb_seq");
        super.new(name);
    endfunction

    virtual task body();
        bit [15:0]   rdata;
        int unsigned polls;

        print_items = $test$plusargs("PRINT_ITEM");

        `uvm_info(get_type_name(),
                  $sformatf("===== job %0d: program CSRs =====", job_id), UVM_LOW)

        // 1. Base addresses and strides
        apb_write(CSR_A_BASE,   16'(a_base),   "A_BASE");
        apb_write(CSR_B_BASE,   16'(b_base),   "B_BASE");
        apb_write(CSR_C_BASE,   16'(c_base),   "C_BASE");
        apb_write(CSR_A_STRIDE, 16'(a_stride), "A_STRIDE");
        apb_write(CSR_B_STRIDE, 16'(b_stride), "B_STRIDE");
        apb_write(CSR_C_STRIDE, 16'(c_stride), "C_STRIDE");

        // 2. Start
        `uvm_info(get_type_name(),
                  $sformatf("===== job %0d: START =====", job_id), UVM_LOW)
        apb_write(CSR_START, 16'h0001, "START");

        // 3. Poll DONE
        polls = 0;
        do begin
            polls++;
            apb_read(CSR_DONE, rdata, $sformatf("DONE (poll %0d)", polls));
        end while ((rdata[0] !== 1'b1) && (polls < max_polls));

        if (rdata[0] !== 1'b1) begin
            `uvm_error(get_type_name(),
                       $sformatf("job %0d: DONE still 0 after %0d polls", job_id, polls))
        end
        else begin
            `uvm_info(get_type_name(),
                      $sformatf("===== job %0d: DONE = 1 after %0d polls =====",
                                job_id, polls), UVM_LOW)
        end

        // 4. FLAGS
        apb_read(CSR_FLAGS, rdata, "FLAGS");
        if (rdata !== 16'h0000) begin
            `uvm_error(get_type_name(),
                       $sformatf("job %0d: FLAGS expected 0000 got %04h", job_id, rdata))
        end
    endtask

    // -------------------------------------------------------------------------
    // One APB write. Fields are set directly instead of randomize(): the VIP
    // item has constraint c_addr { addr[1:0] == 0; }, but this DUT uses
    // 16-bit registers at 2-byte aligned addresses (0x02, 0x0A, 0x0E ...).
    // -------------------------------------------------------------------------
    task apb_write(bit [7:0] addr, bit [15:0] data, string reg_name);
        apb_master_seq_item tr;

        tr = apb_master_seq_item::type_id::create("tr");
        start_item(tr);
        tr.apb_tr = apb_base_seq_item::WRITE;
        tr.addr   = addr;
        tr.data   = data;
        tr.delay  = 0;
        finish_item(tr);

        `uvm_info(get_type_name(),
                  $sformatf("[job%0d] APB WRITE %-16s addr=0x%02h data=0x%04h",
                            job_id, reg_name, addr, data), UVM_MEDIUM)
        if (print_items) begin
            tr.print();
        end
    endtask

    // -------------------------------------------------------------------------
    // One APB read. The driver copies PRDATA into tr.data before item_done().
    // -------------------------------------------------------------------------

    task apb_read(bit [7:0] addr, output bit [15:0] data, input string reg_name);
        apb_master_seq_item tr;

        tr = apb_master_seq_item::type_id::create("tr");
        start_item(tr);
        tr.apb_tr = apb_base_seq_item::READ;
        tr.addr   = addr;
        tr.data   = '0;
        tr.delay  = 0;
        finish_item(tr);

        data = tr.data[15:0];

        `uvm_info(get_type_name(),
                  $sformatf("[job%0d] APB READ  %-16s addr=0x%02h data=0x%04h",
                            job_id, reg_name, addr, data), UVM_MEDIUM)
        if (print_items) begin
            tr.print();
        end
    endtask

endclass
