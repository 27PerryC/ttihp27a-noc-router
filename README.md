![](../../workflows/gds/badge.svg) ![](../../workflows/docs/badge.svg) ![](../../workflows/test/badge.svg)

# 3x3 NoC router (Tiny Tapeout IHP27a)

A 3-input, 3-output, 8-bit packet router for one Tiny Tapeout tile on IHP
SG13CMOS5L (`ihp-sg13cmos5l`):
- each input has a depth-2 FIFO;
- each output has a depth-2 stage with round-robin arbitration;
- all transfers use ready/valid handshakes with backpressure.

A shared selector multiplexes the 24 user pins between the three ports and
a status byte.

- [Datasheet: pinout, host protocol, timing and how to test](docs/info.md)
- Top module: `tt_um_carson_perry_noc_router` (`src/`)
- Run the project at 10 MHz. The internal logic is constrained for 20 ns
  (50 MHz) at the tile pins. The external protocol through the chip pads
  and multiplexer has been modelled for 10 MHz under the assumptions
  listed in the datasheet; it has not been measured.

## Repository

| Path | Contents |
| --- | --- |
| `src/` | Verilog sources and the LibreLane configuration (`config.json`) |
| `test/` | cocotb testbench (RTL and gate level); see `test/README.md` |
| `docs/info.md` | Datasheet |
| `info.yaml` | Tiny Tapeout project metadata |
| `.github/workflows/` | Official Tiny Tapeout GDS, precheck, gate-level test, viewer and docs workflows |

## Testing

```sh
cd test
make -B            # RTL simulation
```

The GitHub Actions build the GDS with the official Tiny Tapeout flow, run
the precheck and repeat the test on the gate-level netlist.

## Physical implementation results

**Status of these numbers.** They come from a local run of the official
Tiny Tapeout flow: LibreLane 3.1.0 in its official container image,
IHP-Open-PDK `e73adb40`, and these exact sources and `src/config.json`. A
rebuild from a clean checkout reproduced the netlist byte for byte and the
GDS geometry exactly. They are **not** results of this repository's GitHub
Actions, which build the submitted GDS and run the authoritative precheck.
They are **not** silicon measurements; no chip has been made.

| Metric | Result |
| --- | --- |
| Die (one 1×1 tile) | 202 × 155 µm (31,318 µm²) |
| Standard cells | 1,164 cells, 20,477 µm², 70.8% of the core area |
| Of which clock buffers | 41 (1,686 µm²) |
| Of which hold-repair buffers | 206 |
| Flip-flops | 150 |
| Clock constraint | 20 ns (50 MHz), with 20% I/O delay and 0.25 ns clock uncertainty |
| Setup, worst slack | +9.253 ns (slow corner, 1.08 V, 125 °C), total negative slack 0 |
| Hold, worst slack | +0.115 ns (fast corner, 1.32 V, −40 °C), total negative slack 0 |
| Timing corners | Slow, typical and fast, all with zero setup or hold violations |
| Slew, capacitance and fanout violations | 0 in every corner |
| Routing | 32,053 µm of wire, 6,548 vias, 0 DRC violations after detailed routing |
| DRC, LVS and antenna checks | 0 Magic DRC errors, 0 LVS errors, 0 antenna violations |
| Power (estimate) | 1.82 mW at 50 MHz, flow default (typical) corner, vectorless default switching activity |

Extraction uses the flow's single nominal RC corner. The power figure is a
tool estimate with assumed activity. It is not measured, and at the 10 MHz
operating clock the dynamic part would be lower.

### Clock tree, hold repair and the timing–area tradeoff

**Clock tree.** The flow builds an H-tree of buffers from the clock pin to
the 150 flip-flops. With the template default, the tree synthesis inserted
no buffers on the upper levels of this small tree. The root buffer then
drove 16 loads, twice the cell library's limit of 8. The flow's own checks
passed; signoff timing reported the fanout violation. Setting
`CTS_DISTANCE_BETWEEN_BUFFERS` to 100 µm forces buffers along the trunk,
and the worst clock fanout becomes 8. This was a one-variable experiment:

| Buffer distance | Fanout violations | Clock buffers | Area used | Power (estimate) |
| --- | --- | --- | --- | --- |
| default (0) | 1 | 49 (1,874 µm²) | 70.90% | 1.842 mW |
| 50 µm | 0 | 55 (2,016 µm²) | 71.84% | 1.883 mW |
| **100 µm (used)** | **0** | **41 (1,686 µm²)** | **70.75%** | **1.823 mW** |

100 µm removes the violation with fewer clock buffers, less area and less
power than the default. Clock skew between flip-flops is 0.04–0.08 ns, and
insertion delay is at most 0.51 ns in the slow corner.

**Hold repair.** A hold check requires data launched at a clock edge not to
reach the next flip-flop before that flip-flop has captured the previous
value. Many paths here are short, for example flip-flop to flip-flop
through one or two gates. The constraints apply the 0.25 ns clock
uncertainty to hold as well as setup, and the flow adds a 0.1 ns repair
margin, so every short path needs at least 0.35 ns of hold slack. After
the clock tree, 148 endpoints fell short. The repair step inserted 206
delay buffers on those paths. This preserved timing closure at 50 MHz:
hold worst slack +0.115 ns and setup worst slack +9.253 ns, with no setup
or hold violations in any of the three corners. None of these buffers is on
a path that touches an I/O pin.

**Tradeoff.** The design has a lot of setup slack (+9.25 ns of 20 ns), so
the binding constraint is hold, not speed. Closing hold cost area:
- placement repair: 15,373 µm² at 53% utilization;
- after clock tree synthesis: 17,113 µm²;
- after hold repair: 20,477 µm² at 70.8%.

Hold repair added about 3,360 µm² (+20%); the clock tree added about
1,740 µm². Because setup slack is large, the added delay did not reduce
the 50 MHz timing closure. Relaxing the uncertainty or the hold margin would save area
but weaken the timing guarantee, so the constraints were left unchanged.
The design still routes with no congestion overflow and no DRC violations.

## Licence and attribution

Apache License 2.0 (see `LICENSE`).
- **Original work by Carson Perry:** the router RTL in `src/`, the
  directed test in `test/test.py` and the datasheet text.
- **From the Tiny Tapeout
  [ttihp-verilog-template](https://github.com/TinyTapeout/ttihp-verilog-template)
  (Apache-2.0):** the repository structure, the workflows, `.gitignore`,
  `LICENSE`, `test/requirements.txt`, and the skeletons of `info.yaml`,
  `docs/info.md`, `src/config.json`, `test/Makefile`, `test/tb.v`,
  `test/tb.gtkw`, `test/README.md` and `test/test.py`.

Each template-derived file that was changed carries a notice describing
the change. This README replaces the template's README.

Learn more about Tiny Tapeout at https://tinytapeout.com.
