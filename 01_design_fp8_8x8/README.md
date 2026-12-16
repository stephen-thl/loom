# FP8 8x8 systolic matrix multiplier with an APB interface

A sample integer 4x4 systolic matrix multiplier, converted to FP8 (e3m4,
bias 3), combined into an 8x8 array from four 4x4 blocks, and put behind an
APB register interface. It was built in four steps; every step's top level is
still here and has its own directed testbench:

| Step | Top module | What it adds | Testbench (`TB=`) |
|---|---|---|---|
| 1 | `fp8_mul`, `fp8_add` | FP8 multiplier and adder | `fp8`, `ref_check` |
| 2 | `matmul_4x4_with_ram` | 4x4 systolic array with FP8 MACs, RAMs, start/done FSM, sticky flags | `matmul_4x4` |
| 3 | `matmul_8x8_with_ram` | 8x8 array from four 4x4 blocks (2x2 grid), six RAMs | `matmul_8x8` |
| 4 | `apb_matmul_8x8_with_ram` | APB slave (inside the same module): registers, START / DONE, PE reset, FLAGS | `apb_matmul_8x8` |

An AXI4-Lite front end (protocol adapter + bus-independent CSR block) is in
progress and is not in this folder yet.

**Note on this public version.** The FP8 units and the systolic array are left
out: `hdl/fp8_mul.sv`, `hdl/fp8_add.sv`, `hdl/matmul_4x4.sv`, and the two
reference models `hvl/fp8/fp8_ref_pkg.sv` and `hvl/fp8/fp8_model.py`. They are
described below, and the testbenches, test vectors and filelists are kept, but
the designs in this folder do not build from this repository. The results
below were recorded with the full sources, which are available on request.

## Directory layout

```
01_design_fp8_8x8/
├── hdl/
│   ├── fp8_mul.sv, fp8_add.sv        FP8 units (combinational) [not public]
│   ├── matmul_defs.svh               shared macros (widths, sizes)
│   ├── matmul_4x4.sv                 matmul_4x4: 16 PEs, each an fp8_mac [not public]
│   ├── matmul_8x8.sv                 four 4x4 blocks as one 8x8 array
│   ├── ram.sv                        dual-port RAM, 1024 x 32 bits
│   ├── matmul_4x4_with_ram.sv        step 2 top: 4x4 + RAMs A/B/C + FSM
│   ├── matmul_8x8_with_ram.sv        step 3 top: 8x8 + RAMs A0/A1/B0/B1/C0/C1 + FSM
│   ├── apb_defs.svh, apb_slave.sv    APB register map and slave
│   └── apb_matmul_8x8_with_ram.sv    step 4 top: apb_slave + 8x8 + RAMs A0/A1/B0/B1/C0/C1
├── hvl/
│   ├── fp8/
│   │   ├── tb_fp8.sv                 FP8 units vs Python vectors
│   │   ├── fp8_model.py              Python reference model; writes the two .hex files [not public]
│   │   ├── fp8_mul_vectors.hex, fp8_add_vectors.hex   expected result + flags, 65,536 pairs each
│   │   ├── fp8_ref_pkg.sv            bit-exact SV model of fp8_mul / fp8_add [not public]
│   │   └── tb_fp8_ref_check.sv       SV model vs RTL, all 65,536 pairs
│   └── matmul/
│       ├── tb_matmul_4x4.sv          5 directed cases, 25 checks
│       ├── tb_matmul_8x8.sv          ones / mixed / overflow, expected C from fp8_ref_pkg
│       └── tb_apb_matmul_8x8.sv      APB integration: 3 jobs
└── sim/
    ├── common/                       one filelist per testbench + tests.mk (testbench table)
    ├── verilator/                    Makefile, env_verilator.sh
    └── vcs/                          Makefile, env_vcs.cshrc
```

## FP8 format and flags

- 1 sign bit, 3 exponent bits, 4 mantissa bits, bias 3. Largest finite value 15.5, smallest normal 0.25.
- Exponent 0 reads as zero (denormal inputs are flushed to zero). Exponent 7 is inf (mantissa 0) or NaN; NaN is `8'h78`.
- Round to nearest, ties to even. Results below 0.25 flush to ±0 (underflow), results above 15.5 go to ±inf (overflow).
- `x + (-x) = +0`, `-0 + -0 = -0`.
- Every block reports `flags[3:0] = {overflow, underflow, invalid, inexact}`. Each MAC ORs its multiplier and adder flags; the array ORs all MACs every cycle.
- The flags a user reads are **sticky**: cleared when a job starts, accumulated while it runs, valid after done (the `flags` port of steps 2-3, the FLAGS register of step 4).

## 8x8 array

Four `matmul_4x4` blocks in a 2x2 grid. A flows left to right, B top to bottom:

| Instance | A from | B from | C |
|---|---|---|---|
| u_mm_00 | RAM A0 (rows 0-3) | RAM B0 (cols 0-3) | writes RAM C0, gets cols 4-7 from u_mm_01 |
| u_mm_01 | u_mm_00 | RAM B1 (cols 4-7) | shifts into u_mm_00 |
| u_mm_10 | RAM A1 (rows 4-7) | u_mm_00 | writes RAM C1, gets cols 4-7 from u_mm_11 |
| u_mm_11 | u_mm_10 | u_mm_01 | shifts into u_mm_10 |

- Memory layout (4 FP8 values per 32-bit word, LSB = lowest index): A0/A1 word k = column k of A (rows 0-3 / 4-7); B0/B1 word k = row k of B (cols 0-3 / 4-7); C0/C1 word j = column j of C (rows 0-3 / 4-7). The external ports are 64 bits, `{RAM1, RAM0}`.
- `matmul_4x4.sv` is unchanged from the 4x4 design, so each block still raises its own done at the 4x4 cycle count. `matmul_8x8` ignores those: it counts the C columns as they are written, makes the C address itself, and raises done after the 8th column.
- Timing (cycles from the first cycle of `start_mat_mul`): A0/B0 reads 1-8, A1/B1 reads 5-12, all 64 results latched at 26, C0/C1 written 27-34, done at 35.

## APB register map

8-bit addresses, 16-bit data, zero wait states (PREADY tied high). `apb_defs.svh` holds the map.

| Address | Register | Access | Description |
|---|---|---|---|
| 0x00 | START | W | bit 0 = 1 starts a job (accepted only when idle) |
| 0x02 / 0x04 / 0x06 | MAT_A_ADDR / MAT_B_ADDR / MAT_C_ADDR | R/W | base addresses (10 bits) |
| 0x08 / 0x0A / 0x0C | STRIDE_A / STRIDE_B / STRIDE_C | R/W | address strides (8 bits) |
| 0x0E | DONE | R | bit 0 = job complete |
| 0x10 | FLAGS | R | `{overflow, underflow, invalid, inexact}`, sticky |

`apb_slave` runs `IDLE -> PE_CLEAR -> RUN`: PE_CLEAR resets the processing
elements for one cycle, so jobs run back to back without a global reset; RUN
holds start until the core's done. Writes to START and the configuration
registers are ignored while a job runs. `PRESETn` is asynchronous active-low;
the matmul core uses a synchronous active-high reset.

## Running

Two flows with the same targets and testbench names: `sim/vcs` (VCS + Verdi)
and `sim/verilator` (Verilator + Surfer). Each testbench has its own filelist,
`sim/common/<TB>.f`; `sim/common/tests.mk` lists the testbenches and tests.

```bash
# VCS (tcsh): edit the paths and license server in env_vcs.cshrc first
cd sim/vcs
source env_vcs.cshrc

# Verilator (bash / zsh): only if verilator is not already on PATH
cd sim/verilator
source env_verilator.sh
```

```bash
make help                             # targets and variables
make check                            # tool paths / versions

make regress                          # every test of every testbench
make sim TB=matmul_8x8 TEST=mixed     # one test                 -> <TB>_<TEST>.log
make sim_tb TB=fp8                    # every test of one testbench
make wave TB=apb_matmul_8x8           # Surfer (<TB>_<TEST>.vcd) / Verdi (<TB>_<TEST>.fsdb)
make clean
```

On Verilator `make sim` writes no waveform and `make wave` re-runs the test
with a VCD; on VCS every `make sim` writes `<TB>_<TEST>.fsdb` (except the two
exhaustive FP8 checks) and `make wave` opens it. `NO_WAVE=1` skips the dump,
`PLUSARGS="+a +b"` adds run-time plusargs. Every test
prints `TEST PASS (<name>)` or stops with `TEST FAIL (<name>): ...` (`$fatal`,
so `make` stops). The FP8 vectors were generated by `hvl/fp8/fp8_model.py` (not in the public version).

| TB | TEST | What it checks | Expected |
|---|---|---|---|
| `fp8` | `exhaustive` | all 65,536 input pairs of each unit vs the Python model | `TEST PASS (exhaustive)` |
| `fp8` | `named` | 7 hand-picked cases per unit (exact, inexact, zero, overflow, underflow, NaN, rounding) | `TEST PASS (named)` |
| `ref_check` | `all` | `fp8_ref_pkg` vs `fp8_mul` / `fp8_add`, all 65,536 pairs | `TEST PASS (ref_check)` |
| `matmul_4x4` | `all` | basic, inexact, overflow, underflow, invalid: C and flags | `TEST PASS (all): 25 checks` |
| `matmul_8x8` | `ones` | A = B = 1.0 -> C = 8.0, flags 0000 | `TEST PASS (ones)` |
| `matmul_8x8` | `mixed` | random A, B in {±0.75, ±1, ±1.5}, all 64 elements vs `fp8_ref_pkg` | `TEST PASS (mixed)` |
| `matmul_8x8` | `overflow` | A = B = 2.0 -> C = +inf, flags 1001 | `TEST PASS (overflow)` |
| `apb_matmul_8x8` | `all` | job 1: config + DONE polling; job 2: second START with PE reset; job 3: overflow kept in FLAGS | `TEST PASS (all)` |

## Tools

Last run on Verilator 5.054. The VCS / Verdi flow was written for VCS 2022.06
on the school server and has not been run on this layout.
