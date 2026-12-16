// -----------------------------------------------------------------------------
// matmul_assertions: top-level assertions for the 4x4 matrix multiplier
// -----------------------------------------------------------------------------
// Four assertions on the control / output side of matmul_4x4 (the
// core inside apb_matmul_4x4_with_ram). They are attached
// with bind (bottom of file), so no RTL file is changed.
//
// Timing of one job (from matmul_4x4.sv), counted in PCLK cycles from the first
// clock edge that sees start_mat_mul = 1 (that edge is cycle 0):
//   - clk_cnt counts 0, 1, 2, ... while start_mat_mul is high
//   - row_latch_en at clk_cnt == 4*4 - 4 - 1 + NUM_CYCLES_IN_MAC = 14
//       -> c_data_available goes high and C is written, one column per cycle
//   - done_mat_mul is set when clk_cnt == CYCLES_FOR_MATMUL + NUM_CYCLES_IN_MAC
//       = 14 + 3 = 17
//   - the APB slave then drops start (state RUN -> IDLE), which clears
//     done_mat_mul and c_data_available
//
// $rose(x): x was 0 at the previous clock edge and is 1 now.
// ##N     : N clock cycles later.
// x[*N]   : x stays true for N consecutive cycles.
// -----------------------------------------------------------------------------

module matmul_assertions #(
    parameter int MAT_SIZE  = 4,     // 4x4 matrices
    parameter int CDA_DELAY = 15,    // start -> c_data_available (cycles)
    parameter int DONE_DELAY = 18    // start -> done_mat_mul     (cycles)
) (
    input logic                           clk,
    input logic                           reset,
    input logic                           start_mat_mul,
    input logic                           done_mat_mul,
    input logic                           c_data_available,
    input logic [`AWIDTH-1:0]             c_addr,
    input logic [`AWIDTH-1:0]             address_mat_c,
    input logic [`ADDR_STRIDE_WIDTH-1:0]  address_stride_c
);

    // A1: c_data_available is asserted exactly CDA_DELAY cycles after start,
    //     and not earlier.
    a_start_to_c_avail: assert property (
        @(posedge clk) disable iff (reset)
        $rose(start_mat_mul) |-> (!c_data_available)[*CDA_DELAY] ##1 c_data_available
    ) else $error("TOP A1 failed: c_data_available not asserted %0d cycles after start",
                  CDA_DELAY);

    // A2: done_mat_mul is asserted exactly DONE_DELAY cycles after start,
    //     and not earlier.
    a_start_to_done: assert property (
        @(posedge clk) disable iff (reset)
        $rose(start_mat_mul) |-> (!done_mat_mul)[*DONE_DELAY] ##1 done_mat_mul
    ) else $error("TOP A2 failed: done_mat_mul not asserted %0d cycles after start",
                  DONE_DELAY);

    // A3: once c_data_available rises it stays high for MAT_SIZE cycles,
    //     one cycle per column of C written to the C RAM.
    a_c_avail_one_per_column: assert property (
        @(posedge clk) disable iff (reset)
        $rose(c_data_available) |-> c_data_available[*MAT_SIZE]
    ) else $error("TOP A3 failed: c_data_available dropped before all %0d columns of C",
                  MAT_SIZE);

    // A4: the C RAM address starts at the programmed base address and then
    //     steps by the programmed stride for every column written.
    a_c_addr_base: assert property (
        @(posedge clk) disable iff (reset)
        $rose(c_data_available) |-> (c_addr == address_mat_c)
    ) else $error("TOP A4 failed: first C address %0h != base address %0h",
                  c_addr, address_mat_c);

    a_c_addr_stride: assert property (
        @(posedge clk) disable iff (reset)
        (c_data_available && $past(c_data_available))
            |-> (c_addr == `AWIDTH'($past(c_addr) + address_stride_c))
    ) else $error("TOP A4 failed: C address %0h != previous %0h + stride %0h",
                  c_addr, $past(c_addr), address_stride_c);

endmodule: matmul_assertions


// -----------------------------------------------------------------------------
// Attach to the matmul core. matmul_4x4 has one instance:
//   matmul_uvm_tb.u_dut.u_matmul_4x4.u_top_asrt
// -----------------------------------------------------------------------------

bind matmul_4x4 matmul_assertions u_top_asrt (
    .clk              (clk),
    .reset            (reset),
    .start_mat_mul    (start_mat_mul),
    .done_mat_mul     (done_mat_mul),
    .c_data_available (c_data_available),
    .c_addr           (c_addr),
    .address_mat_c    (address_mat_c),
    .address_stride_c (address_stride_c)
);
