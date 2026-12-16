// -----------------------------------------------------------------------------
// pe_assertions: processing_element assertions, reused at the top level
// -----------------------------------------------------------------------------
// Four assertions written against ONE processing_element (the
// unit-level DUT). The bind statement at the bottom attaches a copy of this
// module to every processing_element in the design, so the same checks run on
// all 16 PEs of the 4x4 matmul without editing the RTL.
//
// PE behavior being checked (from matmul_4x4.sv, processing_element + seq_mac):
//   - out_a / out_b: in_a / in_b registered once (systolic forwarding to the
//     right and down neighbours), so they follow the inputs by 1 cycle.
//   - out_c: the MAC accumulator. seq_mac is 3 stages:
//       cycle 1: register a and b, cycle 2: multiply, cycle 3: add to out.
//     So a product shows up in out_c 3 cycles after its inputs were on
//     in_a/in_b (not 1 cycle).
//     All values are 8 bits, so the product and the sum wrap modulo 256.
//   - reset: clears out_a, out_b, out_c. The PE's reset input is
//     reset || pe_reset, so this also covers the clear before every job.
//
// $past(x, n) is the value x had n clock edges ago.
// -----------------------------------------------------------------------------

module pe_assertions (
    input logic               clk,
    input logic               reset,
    input logic [`DWIDTH-1:0] in_a,
    input logic [`DWIDTH-1:0] in_b,
    input logic [`DWIDTH-1:0] out_a,
    input logic [`DWIDTH-1:0] out_b,
    input logic [`DWIDTH-1:0] out_c
);

    // A1: out_a is in_a from one cycle earlier.
    // (Skipped on the first cycle after reset, when out_a holds the reset value.)
    a_forward_a: assert property (
        @(posedge clk) disable iff (reset)
        !$past(reset) |-> (out_a == $past(in_a))
    ) else $error("PE A1 failed in %m: out_a=%0d is not last cycle's in_a", out_a);

    // A2: out_b is in_b from one cycle earlier.
    a_forward_b: assert property (
        @(posedge clk) disable iff (reset)
        !$past(reset) |-> (out_b == $past(in_b))
    ) else $error("PE A2 failed in %m: out_b=%0d is not last cycle's in_b", out_b);

    // A3: out_c = previous out_c + (in_a * in_b from 3 cycles earlier), 8-bit.
    // Checked only once reset has been low for the 3 cycles the MAC pipeline
    // needs; before that the pipeline still holds reset values.
    a_mac: assert property (
        @(posedge clk) disable iff (reset)
        (!$past(reset, 1) && !$past(reset, 2) && !$past(reset, 3))
        |-> (out_c == `DWIDTH'($past(out_c) + $past(in_a, 3) * $past(in_b, 3)))
    ) else $error("PE A3 failed in %m: out_c=%0d is not old out_c + a*b", out_c);

    // A4: one cycle after reset, all three outputs are 0.
    a_reset_clears: assert property (
        @(posedge clk)
        $past(reset) |-> (out_a == '0 && out_b == '0 && out_c == '0)
    ) else $error("PE A4 failed in %m: outputs not cleared by reset (a=%0d b=%0d c=%0d)",
                  out_a, out_b, out_c);

endmodule: pe_assertions


// -----------------------------------------------------------------------------
// Reuse at the top level: bind by module type.
// -----------------------------------------------------------------------------
// "bind processing_element ..." means: inside EVERY instance of the module
// processing_element, create an instance of pe_assertions named u_pe_asrt,
// connected to that PE's own signals. The 4x4 matmul has 16 PEs (u_pe00..u_pe33),
// so this one statement creates the 16 bound checker instances, e.g.
//   ...u_systolic_pe_matrix.u_pe00.u_pe_asrt
// No RTL file is changed.

bind processing_element pe_assertions u_pe_asrt (
    .clk   (clk),
    .reset (reset),
    .in_a  (in_a),
    .in_b  (in_b),
    .out_a (out_a),
    .out_b (out_b),
    .out_c (out_c)
);
