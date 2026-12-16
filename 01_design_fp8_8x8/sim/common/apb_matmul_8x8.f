// apb_matmul_8x8: FP8 8x8 matmul behind the APB register interface (top: apb_matmul_8x8_with_ram)
// Paths are relative to the simulator directory (sim/vcs or sim/verilator).
// Files marked "not in the public version" are left out of this repository (see README),
// so this testbench does not build from it.
+incdir+../../hdl
// not in the public version: ../../hdl/fp8_mul.sv
// not in the public version: ../../hdl/fp8_add.sv
// not in the public version: ../../hdl/matmul_4x4.sv
../../hdl/matmul_8x8.sv
../../hdl/ram.sv
../../hdl/apb_slave.sv
../../hdl/apb_matmul_8x8_with_ram.sv
../../hvl/matmul/tb_apb_matmul_8x8.sv
