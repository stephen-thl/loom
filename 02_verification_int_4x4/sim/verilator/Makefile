# =============================================================================
# UVM verification of the INT 4x4 matmul + APB -- Verilator flow (Surfer)
#
#   make help                  this text (default target)
#   make check                 show tool paths / versions
#   make compile [ENV=..]      build one testbench (rebuilds when a source changes)
#   make sim [ENV=..]          compile if needed + run         -> <ENV>_sim.log, <ENV>_sim.vcd
#   make inject_top            ENV=sva, job 4: force c_data_available = 0 -> top A1/A3/A4 fail
#   make inject_pe             ENV=sva, job 3: force u_pe11.out_a = 8'hAA   -> PE A1 fails
#   make inject_all            ENV=sva, both injections in one run
#   make <debug> [ENV=..]      one UVM debug run -> <ENV>_<debug>.log, debug is one of
#                                topology config_trace print_env print_item
#                                objection_trace phase_trace verbosity_high
#   make debug_all [ENV=..]    all seven debug runs
#   make regress               sim for every ENV + the three injection runs
#   make wave [ENV=..] [RUN=..] open <ENV>_<RUN>.vcd in Surfer   (RUN default: sim)
#   make clean                 remove everything this flow produced
#
# Testbenches (ENV, default apb):
#   apb   APB master agent, env, sequence, test             DUT apb_matmul_4x4_with_ram
#   mem   RAMs replaced by three UVM memory slave agents     DUT apb_matmul_4x4
#   sva   apb + SVA assertions (bind) + error injection      DUT apb_matmul_4x4_with_ram
#
# Run-time options:
#   UVM_VERBOSITY=UVM_HIGH     (default UVM_MEDIUM; UVM_LOW for ENV=sva)
#   PLUSARGS="+PRINT_TOPOLOGY +PRINT_ENV"
#   NO_WAVE=1                  do not dump a waveform
#     tb plusargs: +PRINT_TOPOLOGY +PRINT_CONFIG +PRINT_ENV +PRINT_ITEM
#                  +TRACE_CONFIG_DB +TRACE_OBJECTION +TRACE_PHASE +NO_WAVE
#   The no-DPI UVM used here cannot read the standard +UVM_*_TRACE switches,
#   so the debug runs use the tb's own +TRACE_* switches (same output).
#
# Assertions: VCD cannot hold SVA; the failures are the "TOP An failed" /
# "PE An failed" lines in the log (check their time stamps in Surfer).
# Last run on Verilator 5.054 with the packed UVM 2020-3.1 (no-DPI) in hvl/uvm_lib.
# =============================================================================

.DEFAULT_GOAL := help

include ../common/tests.mk

ENV  ?= apb
JOBS ?= 8
UVM_VERBOSITY ?= $(if $(filter sva,$(ENV)),UVM_LOW,UVM_MEDIUM)
PLUSARGS ?=

VERILATOR = verilator
SURFER    = surfer

# GNU make (which Verilator uses to build the C++) refuses directories whose
# path contains spaces, so the C++ build dir lives under $(HOME)/.cache.
# --no-MMD plus removing __ver.d keeps relative source paths out of the .d files.
MDIR_ROOT = $(HOME)/.cache/verilator
MDIR = $(MDIR_ROOT)/matmul_uvm_$(ENV)
BIN  = $(MDIR)/V$(TOP_$(ENV))

VL_FLAGS = --binary --no-MMD --timing --assert --sv -j $(JOBS) --trace-vcd \
           --timescale 1ns/1ps +define+VCD \
           -Wno-fatal -Wno-WIDTHEXPAND -Wno-WIDTHTRUNC -Wno-DEFOVERRIDE -Wno-REDEFMACRO \
           +define+UVM_NO_DPI +incdir+$(UVM_LIB) $(INCDIRS) $(DEFINES_$(ENV)) \
           --Mdir $(MDIR) --top-module $(TOP_$(ENV))

# Verilator stops at the first $error by default; keep going so every
# assertion failure shows up in the log.
RUN_ARGS = +UVM_TESTNAME=$(TEST_$(ENV)) +UVM_VERBOSITY=$(UVM_VERBOSITY) \
           +verilator+error+limit+1000 $(PLUSARGS)

DBG_topology        = +PRINT_TOPOLOGY
DBG_config_trace    = +TRACE_CONFIG_DB +PRINT_CONFIG
DBG_print_env       = +PRINT_ENV
DBG_print_item      = +PRINT_ITEM
DBG_objection_trace = +TRACE_OBJECTION
DBG_phase_trace     = +TRACE_PHASE
DBG_verbosity_high  =
verbosity_high: UVM_VERBOSITY = UVM_HIGH

$(BIN): $(DEPS)
	@mkdir -p $(MDIR) && rm -f $(MDIR)/V$(TOP_$(ENV))__ver.d
	$(VERILATOR) $(VL_FLAGS) $(UVM_LIB)/uvm_pkg_all_v2020_3_1_nodpi.svh $(FILES) \
	    > $(ENV)_compile.log 2>&1 || (tail -30 $(ENV)_compile.log; exit 1)
	@echo ">>> build OK: $(BIN)"

compile: $(BIN)

# Summary after every run: $(call SUMMARY,<run>)
define SUMMARY
	@echo "================ $(1) ================"
	@n=$$(grep -c ' failed' $(1).log); [ "$$n" = 0 ] || { echo "assertion failures: $$n"; \
	  grep -oE '(TOP A[0-9]|PE A[0-9]) failed[^:]*' $(1).log | sort | uniq -c; }
	@grep -q "$(PASS_$(ENV))" $(1).log && echo ">>> matrix C check: PASS" || echo ">>> matrix C check: FAIL"
	@echo ">>> log: $(1).log$$(test -f $(1).vcd && echo '   waveform: $(1).vcd')"
endef

# $(call RUN,<name>,<plusargs>): run (waveform <name>.vcd), print the summary
define RUN
	-$(BIN) $(RUN_ARGS) $(if $(filter 1,$(NO_WAVE)),+NO_WAVE,+WAVEFILE=$(1).vcd) $(2) > $(1).log 2>&1
	$(call SUMMARY,$(1))
endef

sim: $(BIN)
	$(call RUN,$(ENV)_sim,)
	@grep -q "$(PASS_$(ENV))" $(ENV)_sim.log && ! grep -q ' failed' $(ENV)_sim.log

$(INJECTS):
	@$(MAKE) --no-print-directory _inject ENV=sva INJ=$@

_inject: $(BIN)
	$(call RUN,sva_$(INJ),$(INJ_$(INJ)))

$(DEBUGS): $(BIN)
	$(call RUN,$(ENV)_$@,$(DBG_$@) +NO_WAVE)

debug_all: $(DEBUGS)

regress:
	@for e in $(ENVS); do $(MAKE) --no-print-directory sim ENV=$$e || exit 1; done
	@for i in $(INJECTS); do $(MAKE) --no-print-directory $$i || exit 1; done
	@echo ">>> regress: apb, mem, sva passed; the injection runs above show the expected failures"

RUN_NAME = $(or $(RUN),sim)
wave:
	@test -f $(ENV)_$(RUN_NAME).vcd || (echo "$(ENV)_$(RUN_NAME).vcd not found, run 'make $(RUN_NAME) ENV=$(ENV)' first"; exit 1)
	$(SURFER) $(ENV)_$(RUN_NAME).vcd &

check:
	@echo "verilator : $$($(VERILATOR) --version 2>/dev/null || echo 'NOT FOUND on PATH')"
	@echo "surfer    : $$(command -v $(SURFER) || echo 'NOT FOUND on PATH')"

clean:
	rm -f *.log *.vcd
	rm -rf $(addprefix $(MDIR_ROOT)/matmul_uvm_,$(ENVS))

help:
	@awk 'NR > 1 && /^# =====/ { exit } NR > 1 { sub(/^# ?/, ""); print }' Makefile

.PHONY: help check compile sim _inject $(INJECTS) $(DEBUGS) debug_all regress wave clean
