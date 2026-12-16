# Testbench table shared by sim/vcs and sim/verilator.
# Paths are relative to the simulator directory (sim/vcs or sim/verilator).
#
#   ENV   DUT                        UVM test          top module      what it adds
#   apb   apb_matmul_4x4_with_ram    matmul_apb_test   matmul_uvm_tb   APB master agent, env, sequence, test
#   mem   apb_matmul_4x4             matmul_mem_test   matmul_mem_tb   RAMs replaced by 3 memory slave agents
#   sva   apb_matmul_4x4_with_ram    matmul_apb_test   matmul_uvm_tb   apb + SVA assertions (bind) + error injection

ENVS = apb mem sva

HDL     = ../../hdl
HVL     = ../../hvl
VIP_DIR = $(HVL)/apb_vip
ENV_DIR = $(HVL)/matmul_env
MEM_DIR = $(HVL)/mem_agent
SVA_DIR = $(HVL)/assertions
UVM_LIB = $(HVL)/uvm_lib

# ---- DUT ----
# matmul_4x4.sv (the integer 4x4 array) is not in the public version of this
# repository (see README), so the DUT does not build from it; with the full
# sources, add $(HDL)/matmul_4x4.sv after apb_slave.sv in both lists.
RTL_apb = $(HDL)/apb_slave.sv $(HDL)/ram.sv $(HDL)/apb_matmul_4x4_with_ram.sv
RTL_mem = $(HDL)/apb_slave.sv $(HDL)/apb_matmul_4x4.sv
RTL_sva = $(RTL_apb)

# ---- testbench ----
VIP_FILES = $(VIP_DIR)/common/apb_if.sv $(VIP_DIR)/common/apb_common_pkg.sv $(VIP_DIR)/master/apb_master_pkg.sv

TB_apb = $(VIP_FILES) $(ENV_DIR)/matmul_uvm_pkg.sv $(ENV_DIR)/matmul_uvm_tb.sv
TB_mem = $(VIP_FILES) $(ENV_DIR)/matmul_uvm_pkg.sv \
         $(MEM_DIR)/mem_if.sv $(MEM_DIR)/mem_pkg.sv $(MEM_DIR)/matmul_mem_pkg.sv $(MEM_DIR)/matmul_mem_tb.sv
TB_sva = $(TB_apb) $(SVA_DIR)/matmul_assertions.sv $(SVA_DIR)/pe_assertions.sv $(SVA_DIR)/error_inject.sv

INCDIRS = +incdir+$(HDL) +incdir+$(VIP_DIR)/common +incdir+$(VIP_DIR)/master +incdir+$(ENV_DIR) +incdir+$(MEM_DIR)

DEFINES_apb =
DEFINES_mem =
DEFINES_sva = +define+MATMUL_SVA

TOP_apb = matmul_uvm_tb
TOP_mem = matmul_mem_tb
TOP_sva = matmul_uvm_tb

TEST_apb = matmul_apb_test
TEST_mem = matmul_mem_test
TEST_sva = matmul_apb_test

# Line printed when matrix C is correct
PASS_apb = ALL APB + 4x4 INTEGER MATMUL TESTS PASSED
PASS_mem = MEMORY AGENT TEST PASSED
PASS_sva = $(PASS_apb)

# Error injection runs (ENV=sva only): name -> plusargs
INJECTS = inject_top inject_pe inject_all
INJ_inject_top = +INJECT_TOP
INJ_inject_pe  = +INJECT_PE
INJ_inject_all = +INJECT_TOP +INJECT_PE

# UVM debug runs (any ENV)
DEBUGS = topology config_trace print_env print_item objection_trace phase_trace verbosity_high

FILES = $(RTL_$(ENV)) $(TB_$(ENV))
DEPS  = $(FILES) $(wildcard $(HDL)/*.svh $(VIP_DIR)/*/*.svh $(ENV_DIR)/*.svh $(MEM_DIR)/*.sv $(MEM_DIR)/*.svh $(SVA_DIR)/*.sv) \
        ../common/tests.mk
