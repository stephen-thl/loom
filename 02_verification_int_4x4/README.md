# UVM verification of the INT 4x4 matrix multiplier with APB

A UVM testbench for the **integer** 4x4 systolic matrix multiplier
behind an APB slave. It was built in three steps; each step is one testbench
(`ENV=`) and they share the sources in `hvl/`:

| ENV | DUT | What it adds | Passing run |
|---|---|---|---|
| `apb` | `apb_matmul_4x4_with_ram` | APB master agent (adapted VIP), env, sequence and test: configure the CSRs, START, poll DONE, check every element of C over 4 jobs | `ALL APB + 4x4 INTEGER MATMUL TESTS PASSED` |
| `mem` | `apb_matmul_4x4` | RAMs removed from the DUT; three UVM memory slave agents play RAM A, B (reads) and C (writes); a virtual sequence runs them with the APB sequence | `MEMORY AGENT TEST PASSED` |
| `sva` | `apb_matmul_4x4_with_ram` | `apb` + SVA assertions attached with `bind` (4 top-level, 4 per PE on all 16 PEs) and force / release error injection that shows they fire | 0 assertion failures, C check PASS |

> The DUT here is the **integer 4x4** design, not the FP8 8x8 design in
> `../01_design_fp8_8x8`. Moving this environment to the FP8 8x8 + AXI4-Lite
> DUT is the next step (see the top-level README).

**Note on this public version.** `hdl/matmul_4x4.sv`, the integer 4x4 array
from the course's sample design, is left out, so the DUT does not build from
this repository; the testbench, VIP, agents and assertions are all here. The
results below were recorded with the full sources.

## Directory layout

```
02_verification_int_4x4/
├── hdl/                              DUT (integer 4x4)
│   ├── matmul_defs.svh, apb_defs.svh shared macros, APB register map (same as 01)
│   ├── apb_slave.sv                  APB slave: CSRs, START / DONE, PE reset
│   ├── matmul_4x4.sv                 matmul_4x4 with integer MACs, RAM read enables brought out as ports [not public]
│   ├── ram.sv                        dual-port RAM, 1024 x 32 bits
│   ├── apb_matmul_4x4_with_ram.sv    ENV apb / sva: apb_slave + matmul_4x4 + RAMs A/B/C
│   └── apb_matmul_4x4.sv             ENV mem: apb_slave + matmul_4x4, memory ports at the top
├── hvl/
│   ├── apb_vip/                      APB master VIP (common/ + master/), adapted from asveske/apb_vip
│   ├── matmul_env/                   env, APB sequence, test, package, top matmul_uvm_tb
│   ├── mem_agent/                    memory slave agent (if, item, sequencer, seq, driver, agent)
│   │                                 + mem env, virtual sequence, test, top matmul_mem_tb
│   ├── assertions/                   matmul_assertions.sv, pe_assertions.sv, error_inject.sv
│   └── uvm_lib/                      packed UVM 2020-3.1 for Verilator (VCS uses its own UVM 1.2)
└── sim/
    ├── common/tests.mk               file lists, tops, tests and pass strings of the three ENVs
    ├── verilator/                    Makefile, env_verilator.sh
    └── vcs/                          Makefile, env_vcs.cshrc
```

## Running

Two flows with the same targets: `sim/vcs` (VCS + Verdi) and `sim/verilator`
(Verilator + Surfer). Both take their sources from `sim/common/tests.mk`.

```bash
# VCS (tcsh): edit the paths and license server in env_vcs.cshrc first
cd sim/vcs
source env_vcs.cshrc

# Verilator (bash / zsh): only if verilator is not already on PATH
cd sim/verilator
source env_verilator.sh
```

```bash
make help                    # targets and variables
make check                   # tool paths / versions

make regress                 # apb, mem, sva + the three injection runs
make sim ENV=mem             # one testbench                    -> <ENV>_sim.log
make inject_top              # top-level assertions fire
make wave ENV=sva RUN=inject_top
make sim NO_WAVE=1           # skip the waveform dump
make clean
```

Both flows have the same targets. Every run writes `<ENV>_<run>.log` and a
waveform (`.vcd` on Verilator, `.fsdb` on VCS), then prints a summary:

```
================ sva_inject_top ================
assertion failures: 3
   1 TOP A1 failed
   1 TOP A3 failed
   1 TOP A4 failed
>>> matrix C check: FAIL
>>> log: sva_inject_top.log   waveform: sva_inject_top.vcd
```

| Target | Variables | What it does |
|---|---|---|
| `compile` | `ENV` | build (rebuilds when a source changes) |
| `sim` | `ENV`, `UVM_VERBOSITY`, `PLUSARGS` | run; fails if C is wrong or an assertion fails |
| `inject_top`, `inject_pe`, `inject_all` | | ENV=sva with error injection (expected to fail, see below) |
| `topology`, `config_trace`, `print_env`, `print_item`, `objection_trace`, `phase_trace`, `verbosity_high` | `ENV` | one UVM debug run each, own log |
| `debug_all` | `ENV` | all seven debug runs |
| `regress` | | `sim` for every ENV + the three injection runs |
| `wave` | `ENV`, `RUN` | open `<ENV>_<RUN>` (default `sim`) in Surfer / Verdi |
| `clean` | | remove everything the flow produced |

Testbench plusargs (`PLUSARGS="..."`): `+PRINT_TOPOLOGY`, `+PRINT_CONFIG`,
`+PRINT_ENV`, `+PRINT_ITEM`, `+TRACE_CONFIG_DB`, `+TRACE_OBJECTION`,
`+TRACE_PHASE`, `+NO_WAVE`. The no-DPI UVM used with Verilator cannot read the
standard `+UVM_*_TRACE` switches, so the Verilator debug runs use the
testbench's own `+TRACE_*` switches instead (same output).

## ENV apb: jobs

| Job | A, B | Expected C | Checks |
|---|---|---|---|
| 1, 2 | all 1 | all 4 | CSR writes, START / DONE, one PE reset per job, every element of C |
| 3 | distinct values | from the testbench model | catches row / column swaps |
| 4 | all 0x10 | wraps to 0x00 | 8-bit accumulation |

## ENV sva: assertions

Top level (`matmul_assertions.sv`, bound to `matmul_4x4`):

| Label | Assertion | Checks |
|---|---|---|
| A1 | `a_start_to_c_avail` | `c_data_available` rises 15 cycles after `start_mat_mul` rises |
| A2 | `a_start_to_done` | `done_mat_mul` rises 18 cycles after `start_mat_mul` rises |
| A3 | `a_c_avail_one_per_column` | `c_data_available` stays high for 4 cycles (one per column of C) |
| A4 | `a_c_addr_base`, `a_c_addr_stride` | first C write at `address_mat_c`, then + `address_stride_c` |

Processing element (`pe_assertions.sv`, bound to all 16 `processing_element`):

| Label | Assertion | Checks |
|---|---|---|
| A1 | `a_forward_a` | `out_a` = `in_a` of the previous cycle |
| A2 | `a_forward_b` | `out_b` = `in_b` of the previous cycle |
| A3 | `a_mac` | `out_c` = previous `out_c` + `in_a * in_b` from 3 cycles earlier (8-bit) |
| A4 | `a_reset_clears` | one cycle after reset, `out_a`, `out_b`, `out_c` are 0 |

Error injection (`error_inject.sv`, bound into the testbench top, off unless a plusarg asks for it):

| Run | Injection | Expected |
|---|---|---|
| `inject_top` | job 4: force `c_data_available = 0` for 3 cycles when C writes start | TOP A1, A3, A4 fail; C check fails |
| `inject_pe` | job 3: force `u_pe11.out_a = 8'hAA` for 2 cycles | PE A1 fails 3 times in `u_pe11`; C check fails |
| `inject_all` | both | both sets of failures |

On VCS the SVA build dumps with `"+all"` and `$fsdbDumpSVA`, so every
assertion shows up in Verdi. VCD cannot hold SVA; on Verilator use the time
stamp of each `failed` line in the log.

## Notes

- `hvl/apb_vip` is adapted from [asveske/apb_vip](https://github.com/asveske/apb_vip) (master + common only).
- The Verilator C++ build directories are `~/.cache/verilator/matmul_uvm_<ENV>`, because GNU make cannot build in a path with spaces. `make clean` removes them.
- Last run on Verilator 5.054. The VCS flow was written for VCS 2022.06 on the school server and has not been run on this layout.
