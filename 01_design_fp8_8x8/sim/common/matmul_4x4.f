// matmul_4x4: FP8 4x4 systolic matmul with RAMs and start/done FSM
// Paths are relative to the simulator directory (sim/vcs or sim/verilator).
// Files marked "not in the public version" are left out of this repository (see README),
// so this testbench does not build from it.
+incdir+../../hdl
// not in the public version: ../../hdl/fp8_mul.sv
// not in the public version: ../../hdl/fp8_add.sv
// not in the public version: ../../hdl/matmul_4x4.sv
../../hdl/ram.sv
../../hdl/matmul_4x4_with_ram.sv
../../hvl/matmul/tb_matmul_4x4.sv
