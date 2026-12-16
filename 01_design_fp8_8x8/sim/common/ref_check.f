// ref_check: SV reference model (fp8_ref_pkg) vs the RTL FP8 units, all 65,536 pairs
// Paths are relative to the simulator directory (sim/vcs or sim/verilator).
// Files marked "not in the public version" are left out of this repository (see README),
// so this testbench does not build from it.
+incdir+../../hdl
// not in the public version: ../../hdl/fp8_mul.sv
// not in the public version: ../../hdl/fp8_add.sv
// not in the public version: ../../hvl/fp8/fp8_ref_pkg.sv
../../hvl/fp8/tb_fp8_ref_check.sv
