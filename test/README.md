<!--
Modified by Carson Perry (2026) from test/README.md of the Tiny Tapeout
ttihp-verilog-template (Apache-2.0): the generic instructions were replaced by
instructions for this project.
-->

# Router testbench

[cocotb](https://docs.cocotb.org/en/stable/) drives `tb.v`, which instantiates
`tt_um_carson_perry_noc_router`. The single test, `test_router_host_protocol`
in `test.py`, plays the host described in the
[datasheet](../docs/info.md) at 10 MHz:
- all inputs change together 25 ns after the rising edge, with `OUT_READY`
  raised at the same time as `SEL` whenever the host can take a byte;
- the outputs are sampled once, 84 ns after the edge.

It checks:
- the idle status after reset;
- a read of an empty output;
- one transfer per input;
- ordering through FIFO wraparound;
- backpressure, where the fifth byte toward an unread output is refused,
  withdrawn and accepted later;
- consecutive reads;
- round-robin alternation under contention;
- handshakes held low during reset, and reset during traffic.

These simulations check function only. Neither the RTL nor the gate-level
run models delays, so they say nothing about the external timing.

## Requirements

Tested with Icarus Verilog 13.0, Python 3.11, and cocotb 2.1.0 and pytest
8.4.2 (`requirements.txt`). These are the versions the official Tiny Tapeout
GitHub Actions install.

```sh
pip install -r requirements.txt
```

## RTL simulation

```sh
make -B
```

Expected result: the summary table lists `test_router_host_protocol` as
passing with no failures. `make` can return success even when a test fails,
so check the results file:

```sh
python -m cocotb_tools.check_results results.xml
```

## Gate-level simulation

The `gl_test` job of the GitHub `gds` workflow does this automatically. It
copies the hardened netlist `tt_submission/*.v` to `gate_level_netlist.v` and
runs `make` with `GATES=yes`.

To run it locally, you need the hardened netlist and the IHP standard-cell
Verilog models of the PDK used by the flow (`ihp-sg13cmos5l`). Then:

```sh
cp ../tt_submission/tt_um_carson_perry_noc_router.v gate_level_netlist.v
make -B GATES=yes PDK=ihp-sg13cmos5l PDK_ROOT=/path/to/pdk-root
python -m cocotb_tools.check_results results.xml
```

`PDK_ROOT` is the directory that contains `ihp-sg13cmos5l/libs.ref`.

## Waveforms

Each run writes `tb.fst`. To view it in GTKWave with the saved signal layout:

```sh
gtkwave tb.fst tb.gtkw
```

Or with Surfer:

```sh
surfer tb.fst
```

For VCD instead of FST, change `$dumpfile("tb.fst")` in `tb.v` to
`$dumpfile("tb.vcd")` and run `make -B FST=`.
