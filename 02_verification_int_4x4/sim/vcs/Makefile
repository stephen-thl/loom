# =============================================================================
# UVM verification of the INT 4x4 matmul + APB -- VCS flow (Verdi)
#
#   tcsh; source env_vcs.cshrc   (edit the paths and license server first)
#
#   make help                  this text (default target)
#   make check                 show tool paths / versions
#   make compile [ENV=..]      build one testbench (rebuilds when a source changes)
#   make sim [ENV=..]          compile if needed + run         -> <ENV>_sim.log, <ENV>_sim.fsdb
#   make inject_top            ENV=sva, job 4: force c_data_available = 0 -> top A1/A3/A4 fail
#   make inject_pe             ENV=sva, job 3: force u_pe11.out_a = 8'hAA   -> PE A1 fails
#   make inject_all            ENV=sva, both injections in one run
#   make <debug> [ENV=..]      one UVM debug run -> <ENV>_<debug>.log, debug is one of
#                                topology config_trace print_env print_item
#                                objection_trace phase_trace verbosity_high
#   make debug_all [ENV=..]    all seven debug runs
#   make regress               sim for every ENV + the three injection runs
#   make wave [ENV=..] [RUN=..] open <ENV>_<RUN>.fsdb in Verdi   (RUN default: sim)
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
#
# VCS uses its built-in UVM 1.2. With ENV=sva the tb dumps with "+all" and
# $fsdbDumpSVA, so every assertion shows up in Verdi (waveform / Assertion view).
# =============================================================================

.DEFAULT_GOAL := help

include ../common/tests.mk

ENV ?= apb
UVM_VERBOSITY ?= $(if $(filter sva,$(ENV)),UVM_LOW,UVM_MEDIUM)
PLUSARGS ?=

VCS   = $(VCS_HOME)/bin/vcs
VERDI = $(VERDI_HOME)/bin/verdi

BIN = simv_$(ENV)

# -kdb -lca always on so Verdi can load the design
VCS_FLAGS = -full64 -sverilog -ntb_opts uvm-1.2 -timescale=1ns/1ps \
            -debug_access+all -kdb -lca +define+FSDB \
            $(INCDIRS) $(DEFINES_$(ENV)) -top $(TOP_$(ENV)) -o $(BIN)

RUN_ARGS = +UVM_TESTNAME=$(TEST_$(ENV)) +UVM_VERBOSITY=$(UVM_VERBOSITY) $(PLUSARGS)

DBG_topology        = +PRINT_TOPOLOGY
DBG_config_trace    = +UVM_CONFIG_DB_TRACE +UVM_RESOURCE_DB_TRACE +PRINT_CONFIG
DBG_print_env       = +PRINT_ENV
DBG_print_item      = +PRINT_ITEM
DBG_objection_trace = +UVM_OBJECTION_TRACE
DBG_phase_trace     = +UVM_PHASE_TRACE
DBG_verbosity_high  =
verbosity_high: UVM_VERBOSITY = UVM_HIGH

$(BIN): $(DEPS)
	$(VCS) $(VCS_FLAGS) $(FILES) -l $(ENV)_compile.log

compile: $(BIN)

# Summary after every run: $(call SUMMARY,<run>)
define SUMMARY
	@echo "================ $(1) ================"
	@n=$$(grep -c ' failed' $(1).log); [ "$$n" = 0 ] || { echo "assertion failures: $$n"; \
	  grep -oE '(TOP A[0-9]|PE A[0-9]) failed[^:]*' $(1).log | sort | uniq -c; }
	@grep -q "$(PASS_$(ENV))" $(1).log && echo ">>> matrix C check: PASS" || echo ">>> matrix C check: FAIL"
	@echo ">>> log: $(1).log$$(test -f $(1).fsdb && echo '   waveform: $(1).fsdb')"
endef

# $(call RUN,<name>,<plusargs>): run (waveform <name>.fsdb), print the summary
define RUN
	-./$(BIN) $(RUN_ARGS) $(if $(filter 1,$(NO_WAVE)),+NO_WAVE,+WAVEFILE=$(1).fsdb) $(2) -l $(1).log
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
	$(call RUN,$(ENV)_$@,$(DBG_$@))

debug_all: $(DEBUGS)

regress:
	@for e in $(ENVS); do $(MAKE) --no-print-directory sim ENV=$$e || exit 1; done
	@for i in $(INJECTS); do $(MAKE) --no-print-directory $$i || exit 1; done
	@echo ">>> regress: apb, mem, sva passed; the injection runs above show the expected failures"

RUN_NAME = $(or $(RUN),sim)
wave:
	@test -f $(ENV)_$(RUN_NAME).fsdb || (echo "$(ENV)_$(RUN_NAME).fsdb not found, run 'make $(RUN_NAME) ENV=$(ENV)' first"; exit 1)
	$(VERDI) -dbdir $(BIN).daidir -ssf $(ENV)_$(RUN_NAME).fsdb -nologo &

check:
	@echo "VCS_HOME   : $${VCS_HOME:-NOT SET (source env_vcs.cshrc)}"
	@echo "VERDI_HOME : $${VERDI_HOME:-NOT SET (source env_vcs.cshrc)}"
	@test -x $(VCS) && $(VCS) -ID 2>/dev/null | head -3 || echo "vcs        : NOT FOUND at $(VCS)"

clean:
	rm -rf simv_* csrc DVEfiles ucli.key vc_hdrs.h tr_db.log *.log *.fsdb \
	       novas.conf novas.rc novas.log novas_dump.log verdi_config_file verdiLog

help:
	@awk 'NR > 1 && /^# =====/ { exit } NR > 1 { sub(/^# ?/, ""); print }' Makefile

.PHONY: help check compile sim _inject $(INJECTS) $(DEBUGS) debug_all regress wave clean
