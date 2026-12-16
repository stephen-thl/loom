# FP8 systolic matrix multiplier: design and verification

Two stages of one project, each in its own folder and each runnable on its
own.

**Note on this public version.** A few files are left out so that this
repository cannot be used as a ready-made solution to the course assignment
it grew from: the FP8 units (`fp8_mul.sv`, `fp8_add.sv`), the 4x4 array
(`matmul_4x4.sv`, in both folders) and the FP8 reference models
(`fp8_ref_pkg.sv`, `fp8_model.py`). The READMEs still describe them; the full
sources are available on request.

| Folder | What it is |
|--------|------------|
| [`01_design_fp8_8x8/`](01_design_fp8_8x8/) | A sample integer 4x4 systolic matrix multiplier converted to FP8 (e3m4, bias 3), combined into an 8x8 array from four 4x4 blocks, and put behind an APB register interface (START / DONE, PE reset between jobs, sticky FP8 exception flags). Verified by directed self-checking testbenches: an exhaustive check of the FP8 multiplier and adder against a Python model (65,536 input pairs each), a bit-exact SystemVerilog reference model that computes the expected 8x8 results, and an APB integration test. |
| [`02_verification_int_4x4/`](02_verification_int_4x4/) | A UVM environment for the **integer 4x4** matrix multiplier with the APB slave: an APB master agent with env, sequence and test; three UVM memory slave agents that replace the RAMs; and SVA assertions attached with `bind`, with force / release error injection that shows they fire. |

The two folders do not test the same DUT yet: the UVM environment was built on
the integer 4x4 + APB design, while the design work moved on to FP8 8x8. The
next stage moves the UVM environment to the FP8 8x8 design with an AXI4-Lite
interface (see [Status](#status)).

What the two folders cover:

| | 01_design_fp8_8x8 | 02_verification_int_4x4 |
|---|---|---|
| Data type | FP8 e3m4, round to nearest even, flags `{ovf, unf, inv, inx}` | 8-bit integer (wraps) |
| Array | 8x8 from four 4x4 blocks (steps: FP8 units, 4x4, 8x8, APB) | 4x4 |
| Bus | APB (AXI4-Lite in progress) | APB |
| Testbench | directed SV testbenches, Python + SV reference models | UVM: APB agent, memory agents, virtual sequence, SVA + error injection |

```
            APB
             │
    ┌────────▼─────────────────────────────┐
    │ apb_matmul_8x8_with_ram              │  top: APB slave + six RAMs (two each for A, B, C)
    │   ├── apb_slave                      │  CSRs, IDLE → PE_CLEAR → RUN, sticky FLAGS
    │   ├── 6 × ram                        │
    │   └── matmul_8x8                     │
    │         └── 4 × matmul_4x4           │
    │               └── 16 × processing_element (fp8_mul + fp8_add MAC)
    └──────────────────────────────────────┘
```

Both folders have a Verilator + Surfer flow (`sim/verilator`) and a VCS +
Verdi flow (`sim/vcs`) with the same targets. For VCS, edit the paths and
license server in `sim/vcs/env_vcs.cshrc` and source it first;
`sim/verilator/env_verilator.sh` is only needed when verilator is not already
on PATH. Waveforms are FSDB on VCS and VCD on Verilator. Everything was last
run on Verilator 5.054; the VCS flow was written for the school server and has
not been run on this layout.

```bash
cd 01_design_fp8_8x8/sim/verilator       && make regress   # 8 directed tests
cd 02_verification_int_4x4/sim/verilator && make regress   # apb, mem, sva + 3 error-injection runs
```

## Status

| Item | State |
|------|-------|
| FP8 multiplier / adder, exhaustive check against a Python model | done |
| FP8 4x4 systolic matmul, FP8 8x8 from four 4x4 blocks, SV reference model | done |
| FP8 8x8 + APB register interface | done |
| UVM on INT 4x4 + APB: APB agent, memory slave agents, SVA + error injection | done |
| FP8 8x8 + AXI4-Lite interface | ongoing (not in this repository yet) |
| UVM on FP8 8x8 + AXI4-Lite: AXI-Lite agent, 8x8 FP8 memory agents, scoreboard with the FP8 reference model and flag checks, assertions retargeted | planned |
| Functional coverage: FP8 corner values (zero, denormal inputs, max, inf / NaN), flag combinations, back-to-back jobs | planned |

## Third-party code

- `01_design_fp8_8x8/hdl/fp8_mul.sv`, `fp8_add.sv`: the FP8 units are based on
  [fbrosser/DSP48E1-FP](https://github.com/fbrosser/DSP48E1-FP/tree/master/src).
- `02_verification_int_4x4/hvl/apb_vip`: APB master VIP adapted from
  [asveske/apb_vip](https://github.com/asveske/apb_vip); the changes are listed
  in `hvl/apb_vip/CHANGES.md`.
- `02_verification_int_4x4/hvl/uvm_lib`: Accellera UVM, packed for
  Verilator (taken from the Verilator v5.054 source tree; see its README).
