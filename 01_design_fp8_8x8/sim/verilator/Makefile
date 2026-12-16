# =============================================================================
# FP8 matmul design -- Verilator flow (waveform viewer: Surfer)
#
#   make help                  this text (default target)
#   make check                 show tool paths / versions
#   make compile [TB=..]       build one testbench (rebuilds when a source changes)
#   make sim [TB=..] [TEST=..] compile if needed + run one test        -> <TB>_<TEST>.log
#   make sim_tb [TB=..]        every test of one testbench
#   make regress               every test of every testbench
#   make wave [TB=..] [TEST=..] run with a VCD and open it in Surfer   -> <TB>_<TEST>.vcd
#                              (make sim does not dump a waveform)
#   make clean                 remove everything this flow produced
#
# Testbenches (TB, default apb_matmul_8x8) and their tests (TEST, default: the first):
#   fp8             exhaustive named        FP8 mul/add vs Python vectors (65,536 pairs each)
#   ref_check       all                     SV reference model vs the RTL FP8 units
#   matmul_4x4      all                     FP8 4x4 systolic matmul, 25 directed checks
#   matmul_8x8      ones mixed overflow     FP8 8x8 matmul vs the reference model
#   apb_matmul_8x8  all                     FP8 8x8 matmul behind APB (top: apb_matmul_8x8_with_ram)
#
# Every test prints "TEST PASS (<name>)" or stops with "TEST FAIL (<name>): ...".
# Shared sources: ../common/<TB>.f, table in ../common/tests.mk.
# Last run on Verilator 5.054.
# =============================================================================

.DEFAULT_GOAL := help

include ../common/tests.mk

TB   ?= apb_matmul_8x8
TEST ?= $(firstword $(TESTS_$(TB)))
JOBS ?= 8

VERILATOR = verilator
SURFER    = surfer

VL_FLAGS = --binary --timing --assert -j $(JOBS) --trace-vcd \
           --timescale 1ns/1ps +define+VCD -Wno-fatal -Wno-lint -Wno-style

OBJ = obj_dir/$(TB)
BIN = $(OBJ)/V$(TOP_$(TB))

$(OBJ)/V%: $(SRCS)
	@mkdir -p $(OBJ)
	$(VERILATOR) $(VL_FLAGS) --Mdir $(OBJ) --top-module $(TOP_$(TB)) \
	    -f $(COMMON)/$(TB).f > $(TB)_compile.log 2>&1 || (tail -30 $(TB)_compile.log; exit 1)
	@echo ">>> build OK: $(BIN)"

compile: $(BIN)

sim: $(BIN)
	@$(BIN) +TEST=$(TEST) +NO_WAVE $(PLUSARGS) > $(TB)_$(TEST).log 2>&1; \
	 grep -E "TEST (PASS|FAIL)" $(TB)_$(TEST).log || tail -20 $(TB)_$(TEST).log; \
	 grep -q "TEST PASS" $(TB)_$(TEST).log

sim_tb: $(BIN)
	@for t in $(TESTS_$(TB)); do $(MAKE) --no-print-directory sim TB=$(TB) TEST=$$t || exit 1; done

regress:
	@for tb in $(TBS); do $(MAKE) --no-print-directory sim_tb TB=$$tb || exit 1; done
	@echo ">>> regress: every test passed"

wave: $(BIN)
	$(BIN) +TEST=$(TEST) +WAVEFILE=$(TB)_$(TEST).vcd $(PLUSARGS) > $(TB)_$(TEST).log 2>&1 || true
	$(SURFER) $(TB)_$(TEST).vcd &

check:
	@echo "verilator : $$($(VERILATOR) --version 2>/dev/null || echo 'NOT FOUND on PATH')"
	@echo "surfer    : $$(command -v $(SURFER) || echo 'NOT FOUND on PATH')"

clean:
	rm -rf obj_dir *.log *.vcd

help:
	@awk 'NR > 1 && /^# =====/ { exit } NR > 1 { sub(/^# ?/, ""); print }' Makefile

.PHONY: help check compile sim sim_tb regress wave clean
