# Ternary CIM versus a shared MAC

How much cell area does it take to accept a new 16 × 16 ternary matrix–vector product every clock?

At a common **3.5 ns** synthesis target, the conventional design used **21.46% less cell area**. With weights preloaded, the parallel design can accept **one vector per clock** while the shared MAC accepts **one per 259 clocks**. These rates describe the RTL schedule under ideal streaming conditions. The area figures come from historical pre-layout synthesis.

**Equal co-authors** • Manav P. Prajapati and Achyut Bhanderi  
**Supervisor** • Dr. Ankur Changela, Pandit Deendayal Energy University (PDEU)  
[Project credits](AUTHORS.md) · [Run the tests](#run-the-tests) · [Synthesis data](results/synthesis.csv)

## Architecture

![Parallel digital CIM and conventional shared-MAC data paths](images/datapaths.svg)

Both designs compute `Y[c] = sum(W[c][r] × A[r])` over rows 0–15 for each of 16 columns. Weights and activations use two bits each. Codes `00`, `01` and `10` mean zero, +1 and −1. Invalid `11` contributes zero. Each result lies in [−16, +16] and occupies a signed six-bit slice `out_flat[6*c +: 6]` of the 96-bit output.

Both designs store 512 weight bits in flip-flops. Both use active-low asynchronous reset and a weight-write interface with column and row selection. Load the full matrix before comparing results.

- [Digital CIM](rtl/cim/imc_top.v) broadcasts a registered activation vector to 16 columns. Each column keeps 16 weights next to 16 ternary multipliers and reduces the products through four signed addition levels. This is a standard-cell model of local computation, with no analog or SRAM bit-cell model.
- [Conventional](rtl/conventional/conv_top.v) captures activations on an accepted start. A [controller](rtl/conventional/conv_controller.v) sequences a synchronous weight port and one shared MAC. Each sixteenth product completes a column. Read the full output when `done` is high. Starts and weight writes are ignored while busy.

## Run the tests

Use Bash, standard Unix utilities and either Icarus Verilog with VVP or an authorized VCS installation. Run from the repository root. No technology library is needed for functional simulation.

```bash
# Both architectures, including negative tests
./scripts/simulation/run.sh iverilog
# A single case
./scripts/simulation/run.sh iverilog conventional functional
# Alternative commercial simulator
./scripts/simulation/run.sh vcs
```

Arguments are simulator (`iverilog` or `vcs`), design (`cim`, `conventional`, `all`) and test (`functional`, `mutation`, `all`). Defaults are `iverilog all all`. The runner enables SystemVerilog for the testbenches and overrides their 2.0 ns default with `CLK_PERIOD=3.5`. The CIM bench defaults to `imc_top`. Other DUT names mentioned in its original comments are outside this study.

The runner prints a private temporary directory for build and simulation logs. It stops on tool failures or unexpected results. For a mutation it compiles with `INJECT_BUG`, which reverses the product sign. An expected `TB_RESULT: FAIL` counts as detection only with explicit column mismatches and a completed vector count. A timeout does not qualify.

### Verification evidence

| Design | Historical VCS functional | Fresh Icarus 11.0 functional at 3.5 ns | Fresh sign mutation |
|---|---:|---:|---:|
| CIM | 2,728 vectors, 0 errors | 2,728 vectors, 0 errors | Detected, 32,329 errors |
| Conventional | 467 vectors, 0 errors | 467 vectors, 0 errors | Detected, 5,836 errors |

The fresh runs checked 16 columns per vector. Both mutants produced −16 where +16 was expected on the all-positive case. Error totals can vary with random stimulus. The fresh conventional run also confirmed 257 clocks from start to valid output. The historical logs do not establish a 3.5 ns simulation period. A fresh VCS build was blocked at license checkout.

The [CIM bench](tb/tb_imc.v) uses decoded ternary arithmetic. The [conventional bench](tb/tb_conv.v) counts positive and negative products independently and checks latency, busy behavior and reset during computation. The suites use different random generators and vector counts. Passing both suites does not establish exhaustive equivalence or identical stimulus.

## Historical synthesis results

![Cell area and critical path setup slack at a 3.5 ns target](images/synthesis.svg)

| Metric | Digital CIM | Conventional |
|---|---:|---:|
| Total cell area (µm²) | 10,988.93 | 8,630.48 |
| Combinational area (µm²) | 6,432.13 | 3,884.08 |
| Sequential area (µm²) | 4,556.80 | 4,746.39 |
| Cells (sequential) | 3,026 (640) | 2,457 (667) |
| Critical path (ns) | 2.54 | 2.45 |
| Setup slack (ns) | +0.81 | +0.89 |
| Logic levels | 13 | 14 |
| Setup / hold violating paths in QoR | 0 / 0 | 0 / 0 |

The data come from the paired, unsuffixed `imc_top_*` and `conv_top_*` area, timing and QoR reports. Both recorded 3.50 ns. A separate CIM sweep labeled 3.5 ns produced 3,017 cells and is excluded. The zero-valued leakage target was flagged separately in both constraint reports.

Design Compiler W-2024.09 used `compile_ultra`, a 32 nm RVT educational library at TT, 0.78 V and −40 °C, and an enclosed wire-load model (16000). Both runs used 0.05 ns uncertainty, 0.2 ns I/O delays, 0.02 output load in library units, the same input driver and a false path from reset. These are single-corner synthesis estimates. No routed parasitics, silicon measurements, maximum-frequency search or physical signoff are claimed.

### Optional synthesis

[Sanitized Tcl scripts](scripts/synthesis/) require Design Compiler and an independently authorized library. Set `CIM_TARGET_DB` to its absolute database path and `CIM_DRIVER_CELL` to a matching input buffer. Use the same settings for both runs. With `CIM_SAIF` unset, the scripts skip power analysis. Use a separate validated activity file per design if enabling it.

```bash
root="$PWD"
for design in imc conv; do
  (cd "$(mktemp -d)" && pwd && dc_shell -f "$root/scripts/synthesis/dc_$design.tcl") || break
done
```

Run from the repository root with the required environment variables set. Each fresh working directory receives its own reports. The scripts omit mapped exports. They have not been rerun in Design Compiler. Library choices and wire-load defaults can change the results.

## Latency and ideal throughput

| Timing convention | Digital CIM | Conventional |
|---|---|---|
| Result availability | Input captured at E0, output at E1 | Start at E0, done at E257 |
| Minimum launch interval | 1 clock | 259 clocks |
| Ideal vectors/s at 3.5 ns | 285.714 million | 1.103 million |

CIM has two registered stages. Counting both capture edges gives the project's two-edge description. Elapsed time from activation capture to output capture is one period (3.5 ns). For the shared MAC the controller issues reads at E1–E256, consumes products at E2–E257 and returns to idle at E258. Start-to-done takes 899.5 ns. The next start can be accepted at E259.

Ideal throughput equals 1 / (clock period × launch interval in clocks). The **259×** ratio excludes weight loading, I/O stalls and host overhead. It is a calculated streaming limit.

## Preliminary power and energy

Historical low-effort synthesis estimates were about 1.54 mW for CIM and 0.765 mW for the conventional design. The CIM activity spans 2,000 clocks in 4,000 ns, inconsistent with the 3.5 ns constraint. Both reports warn of unannotated sequential outputs. The conventional report also flags primary inputs, and its activity file is missing.

Multiplying these powers by the streaming interval would propagate those errors. No verified energy advantage is claimed. A fair energy study needs matched workloads, fresh activity at the target period and checked annotation coverage before comparing energy per completed vector.
