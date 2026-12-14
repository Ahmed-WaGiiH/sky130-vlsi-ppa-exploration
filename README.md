# Sky130 VLSI PPA Exploration & Pipelined Dot-Product Datapath

Synthesizable Verilog RTL, automated Bash PPA sweep harnesses, and RTL-to-GDSII physical-design exploration on the **SkyWater 130 nm (Sky130) PDK** using **LibreLane 3.0.14** (Yosys, OpenROAD, OpenSTA, Magic, Netgen, KLayout) and **Icarus Verilog**.

## Repository Structure

```text
sky130-vlsi-ppa-exploration/
├── pipelined-dot-product/      # Parameterized Parallel, Pipe-2, and Pipe-max dot-product RTL + Sky130 clock sweeps & GLS
│   ├── src/
│   │   ├── dot_product_par.v       # Authored: Parallel N-multiplier + combinational adder tree
│   │   ├── dot_product_pipe2.v     # Authored: 2-stage pipelined (registered products + adder tree)
│   │   ├── dot_product_pipemax.v   # Authored: Maximally pipelined (registered after every adder-tree level)
│   │   └── dot_product_seq.v       # Course baseline: sequential 1-MAC/cycle reference
│   ├── sweep.sh                    # Automated Part B & Part C minimum clock-period search
│   ├── gls.sh                      # Post-PnR gate-level simulation harness
│   ├── tb_dot.v                    # Self-checking parameterized testbench
│   ├── results.csv                 # Verified Sky130 synthesis & full-flow PPA results
│   └── gls_B_pipemax.log           # Clean post-PnR GLS verification log (409 vectors, 0 errors)
└── mvm-ppa-exploration/        # Matrix-Vector Multiplier multi-corner STA, utilization, metal-layer & floorplan sweeps
    ├── src/matrix_vector_multiplier.v  # Course baseline parameterized MVM design
    ├── sweep.sh                    # Automated 22-run scaling, clock, utilization & routing-layer sweep
    ├── challenge.sh                # Automated floorplan exploration & signoff checker
    ├── config_challenge.json       # Zero-margin absolute floorplan achieving 28.1% die-area reduction
    ├── tb_mvm.v                    # Self-checking testbench
    └── results.csv                 # Verified 22-run Sky130 PPA dataset
```

---

## 1. Pipelined Dot-Product Datapath (`pipelined-dot-product/`)

Designed and compared three parameterized synthesizable Verilog architectures (`generate`-loop adder trees supporting any power-of-2 vector length $N$) against a sequential baseline for signed $W$-bit dot products ($N=4, W=8$, exact 18-bit output):

| Architecture | Latency (cycles) | Initiation Interval | FFs (Synth) | Min Passing Period ($T_{\text{clk}}$) | Max Freq (MHz) | Std-Cell Area at $T_{\min}$ ($\mu\text{m}^2$) | Power at $T_{\min}$ (mW) | DRC / LVS |
| :--- | :---: | :---: | :---: | :---: | :---: | :---: | :---: | :---: |
| `dot_product_seq` (Baseline) | 5 | 4.00 | 104 | 6.1 ns | 163.9 | 13,196.4 | 80.96 | 0 / 0 |
| `dot_product_par` | 2 | 1.00 | 84 | 7.0 ns | 142.9 | 24,638.6 | 39.77 | 0 / 0 |
| `dot_product_pipe2` | 3 | 1.00 | 149 | **4.8 ns** | **208.3** | 26,904.6 | 20.77 | 0 / 0 |
| `dot_product_pipemax` | 4 | 1.00 | 184 | **4.6 ns** | **217.4** | 28,548.6 | 18.72 | 0 / 0 |

### Key Takeaways
- **2-stage pipelining (`dot_product_pipe2`)** cut minimum passing clock period by **31.4%** (`7.0 ns` → `4.8 ns`, **+45.8% frequency**) at a **12.0%** standard-cell area increase (`24,025.5` → `26,904.6 µm²`) while reducing power by **47.8%** vs. `dot_product_par` at $T_{\min}$ due to shorter glitching combinational chains.
- **Maximal pipelining (`dot_product_pipemax`)** pushed $T_{\min}$ down **34.3%** to **4.6 ns** (`217.4 MHz`, **+52.2% frequency**), verified via post-PnR gate-level simulation (`gls_B_pipemax.log`: **409 vectors, 0 errors, latency = 4, interval = 1.00**).
- Also verified synthesis scaling of `dot_product_pipemax` at $N=8, W=8$ (`3,919` cells, `384` FFs, `43,220.2 µm²`).

### Reproduce Simulation & Flow
```bash
cd pipelined-dot-product
# RTL simulation (N=4 or N=8)
iverilog -g2012 -DDUT=dot_product_pipemax -P tb_dot.N=8 -o sim tb_dot.v src/dot_product_pipemax.v
vvp -n sim

# Full LibreLane Sky130 PPA sweep (inside LibreLane nix-shell)
bash sweep.sh
bash gls.sh B_pipemax
```

---

## 2. Matrix-Vector Multiplier PPA & Floorplanning Exploration (`mvm-ppa-exploration/`)

Ran 22 automated synthesis and full RTL-to-GDSII sweeps (`sweep.sh`) plus targeted floorplan optimization (`challenge.sh`, `config_challenge.json`) on a parameterized signed $N \times N$ Matrix-Vector Multiplier on Sky130:

- **Clock Scaling (`N=3, W=8`, 9 PVT/RC corners):** Sweeping `CLOCK_PERIOD` from `40 ns` down to `7 ns` (tightest passing period; `5 ns` fails setup timing) yielded **5.71× higher frequency** at **6.82× power** (`1.78 mW` → `12.16 mW`) and **+7.9% standard-cell area** (`12,321.8` → `13,296.5 µm²`) from timing-driven cell upsizing and buffering.
- **Physical Limits:** `FP_CORE_UTIL` passed up to `50%` and failed detailed placement legalization (`DPL-0036`) at `60%`/`70%`; `RT_MAX_LAYER` passed down to `met4` and hit global routing congestion (`GRT-0116`) on `met3`/`met2`.
- **Floorplanning Challenge (`N=4, W=8, CLOCK_PERIOD=10 ns`):** Switching `FP_SIZING` to `absolute` with zero die-to-core margin (`DIE_AREA = CORE_AREA = [0, 0, 148.12, 133.28]`, 322 sites × 49 rows) and `PL_TARGET_DENSITY_PCT = 60` reduced die area by **28.1%** (`27,451.0` → **`19,741.4 µm²`**) at **90.6% final utilization** with clean DRC, LVS, and Antenna signoff.

### Reproduce Sweeps
```bash
cd mvm-ppa-exploration
# RTL testbench check
iverilog -P tb_mvm.N=4 -o sim tb_mvm.v src/matrix_vector_multiplier.v
vvp -n sim | grep MVM

# Run 22-point Sky130 sweep (inside LibreLane nix-shell)
bash sweep.sh
```

---

## Attribution
Developed as part of **CMPG307 — VLSI Design** (Computer Engineering Department, Cairo University). The baseline sequential dot-product module (`dot_product_seq.v`), matrix-vector multiplier (`matrix_vector_multiplier.v`), testbenches (`tb_dot.v`, `tb_mvm.v`), `collect.py`, `gls.sh`, and starter configs were provided by the course; the parameterized parallel/pipelined RTL (`dot_product_par.v`, `dot_product_pipe2.v`, `dot_product_pipemax.v`), automated PPA/floorplanning sweep scripts (`sweep.sh`, `challenge.sh`), and `config_challenge.json` are my implementation.
