# =============================================================================
# FP8 matmul design -- VCS flow (waveform viewer: Verdi)
#
#   tcsh; source env_vcs.cshrc   (edit the paths and license server first)
#
#   make help                  this text (default target)
#   make check                 show tool paths / versions
#   make compile [TB=..]       build one testbench (rebuilds when a source changes)
#   make sim [TB=..] [TEST=..] compile if needed + run one test        -> <TB>_<TEST>.log
#   make sim_tb [TB=..]        every test of one testbench
#   make regress               every test of every testbench
#   make wave [TB=..] [TEST=..] open that test's FSDB in Verdi          (<TB>_<TEST>.fsdb)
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
# Every run dumps <TB>_<TEST>.fsdb except fp8 exhaustive and ref_check (NO_WAVE=1 skips it).
# Shared sources: ../common/<TB>.f, table in ../common/tests.mk.
# =============================================================================

.DEFAULT_GOAL := help

include ../common/tests.mk

TB   ?= apb_matmul_8x8
TEST ?= $(firstword $(TESTS_$(TB)))

VCS   = $(VCS_HOME)/bin/vcs
VERDI = $(VERDI_HOME)/bin/verdi

VCS_OPTS = -full64 -sverilog -timescale=1ns/1ps -debug_access+all -kdb -lca \
           +vcs+lic+wait +define+FSDB

BIN = simv_$(TB)

# FSDB for every run except the two exhaustive 65,536-pair checks
NO_WAVE_RUNS = fp8_exhaustive ref_check_all
WAVE_ARG = $(if $(or $(filter 1,$(NO_WAVE)),$(filter $(TB)_$(TEST),$(NO_WAVE_RUNS))),+NO_WAVE,+WAVEFILE=$(TB)_$(TEST).fsdb)

simv_%: $(SRCS)
	$(VCS) $(VCS_OPTS) -top $(TOP_$*) -f $(COMMON)/$*.f -o $@ -l $*_compile.log

compile: $(BIN)

sim: $(BIN)
	./$(BIN) +TEST=$(TEST) $(WAVE_ARG) $(PLUSARGS) -l $(TB)_$(TEST).log

sim_tb: $(BIN)
	@for t in $(TESTS_$(TB)); do $(MAKE) --no-print-directory sim TB=$(TB) TEST=$$t || exit 1; done

regress:
	@for tb in $(TBS); do $(MAKE) --no-print-directory sim_tb TB=$$tb || exit 1; done
	@echo ">>> regress: every test passed"

wave:
	@test -f $(TB)_$(TEST).fsdb || (echo "$(TB)_$(TEST).fsdb not found, run 'make sim' first"; exit 1)
	$(VERDI) -sv -dbdir ./$(BIN).daidir -ssf $(TB)_$(TEST).fsdb -nologo &

check:
	@echo "VCS_HOME   : $${VCS_HOME:-NOT SET (source env_vcs.cshrc)}"
	@echo "VERDI_HOME : $${VERDI_HOME:-NOT SET (source env_vcs.cshrc)}"
	@test -x $(VCS) && $(VCS) -ID 2>/dev/null | head -3 || echo "vcs        : NOT FOUND at $(VCS)"

clean:
	rm -rf simv_* csrc ucli.key vc_hdrs.h *.log *.fsdb DVEfiles \
	       novas.conf novas.rc novas.log novas_dump.log verdi_config_file verdiLog

help:
	@awk 'NR > 1 && /^# =====/ { exit } NR > 1 { sub(/^# ?/, ""); print }' Makefile

.PHONY: help check compile sim sim_tb regress wave clean
