# Testbench table shared by sim/vcs and sim/verilator.
#
#   TB              filelist            top module          tests (+TEST=...)
#   fp8             fp8.f               tb_fp8              exhaustive named
#   ref_check       ref_check.f         tb_fp8_ref_check    (one test)
#   matmul_4x4      matmul_4x4.f        tb_matmul_4x4       all
#   matmul_8x8      matmul_8x8.f        tb_matmul_8x8       ones mixed overflow
#   apb_matmul_8x8  apb_matmul_8x8.f    tb_apb_matmul_8x8   all

TBS = fp8 ref_check matmul_4x4 matmul_8x8 apb_matmul_8x8

TOP_fp8            = tb_fp8
TOP_ref_check      = tb_fp8_ref_check
TOP_matmul_4x4     = tb_matmul_4x4
TOP_matmul_8x8     = tb_matmul_8x8
TOP_apb_matmul_8x8 = tb_apb_matmul_8x8

TESTS_fp8            = exhaustive named
TESTS_ref_check      = all
TESTS_matmul_4x4     = all
TESTS_matmul_8x8     = ones mixed overflow
TESTS_apb_matmul_8x8 = all

COMMON = ../common
HDL    = ../../hdl
HVL    = ../../hvl

# Every source (for rebuild-on-change)
SRCS = $(wildcard $(HDL)/*.sv $(HDL)/*.svh $(HVL)/*/*.sv) $(wildcard $(COMMON)/*.f)
