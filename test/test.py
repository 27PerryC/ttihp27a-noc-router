# SPDX-FileCopyrightText: © 2024 Tiny Tapeout
# SPDX-FileCopyrightText: © 2026 Carson Perry
# SPDX-License-Identifier: Apache-2.0
#
# Modified by Carson Perry (2026) from test/test.py of the Tiny Tapeout
# ttihp-verilog-template: the example test was replaced by a directed test
# of the router.
#
# The test acts as the host described in docs/info.md, at 10 MHz:
# - every cycle, SEL, IN_VALID, OUT_READY, the data byte and the destination
#   change together 25 ns after the rising edge;
# - OUT_READY is preasserted with SEL whenever the host can take a byte,
#   never raised in reaction to an OUT_VALID seen in the same cycle;
# - the outputs are sampled once, 84 ns after the rising edge, and a byte is
#   transferred at the next rising edge if VALID and READY were both high.
# These simulations check function only: the RTL and the gate-level netlist
# are simulated without delays.
import cocotb
from cocotb.clock import Clock
from cocotb.triggers import RisingEdge, Timer

PERIOD_NS = 100   # 10 MHz project clock (info.yaml clock_hz)
DRIVE_NS = 25     # inputs change a quarter period after the rising edge
SAMPLE_NS = 84    # single sample, late in the same period

STATUS_IDLE = 0x00                        # all outputs empty, no input full, no error
NOT_EMPTY = lambda port: 1 << port        # status bits 0 to 2
IN_FULL = lambda port: 1 << (3 + port)    # status bits 3 to 5


def drive(dut, sel=3, data=0, dest=0, in_valid=0, out_ready=0):
    dut.ui_in.value = data
    dut.uio_in.value = (dest & 3) | (sel & 3) << 2 | in_valid << 4 | out_ready << 5


async def cycle(dut, **pins):
    """One host cycle, started at a rising edge. Returns the sample at +84 ns."""
    await Timer(DRIVE_NS, unit="ns")
    drive(dut, **pins)
    await Timer(SAMPLE_NS - DRIVE_NS, unit="ns")
    uio = int(dut.uio_out.value)
    sample = {"in_ready": uio >> 6 & 1, "out_valid": uio >> 7 & 1, "uo": int(dut.uo_out.value)}
    await RisingEdge(dut.clk)
    return sample


async def write(dut, src, dest, byte, tries=1):
    """Offer a byte for at most `tries` cycles. A refused offer is withdrawn
    (the next cycle drives IN_VALID low), as the datasheet requires."""
    for _ in range(tries):
        if (await cycle(dut, sel=src, data=byte, dest=dest, in_valid=1))["in_ready"]:
            return True
    return False


async def read(dut, port, tries=8):
    """Read one byte with OUT_READY preasserted together with SEL."""
    for _ in range(tries):
        s = await cycle(dut, sel=port, out_ready=1)
        if s["out_valid"]:
            return s["uo"]          # removed at the rising edge that ended this cycle
    raise AssertionError(f"output {port} never valid")


async def status(dut):
    s = await cycle(dut, sel=3)
    assert s["out_valid"] == 0 and s["in_ready"] == 0   # SEL 3 selects no port
    return s["uo"]


async def reset(dut, probe=False):
    """Hold rst_n low for five cycles with SEL = 3, then release it and wait
    three cycles. With probe, every port is offered a byte and read while
    reset is low: IN_READY and OUT_VALID must stay low."""
    drive(dut)
    dut.ena.value = 1
    dut.rst_n.value = 0
    await RisingEdge(dut.clk)
    for i in range(4):
        if probe and i < 3:
            s = await cycle(dut, sel=i, data=0x99, dest=(i + 1) % 3, in_valid=1, out_ready=1)
            assert s["in_ready"] == 0 and s["out_valid"] == 0, "handshake active in reset"
        else:
            await cycle(dut, sel=3)       # offer withdrawn before release
    await Timer(DRIVE_NS, unit="ns")
    dut.rst_n.value = 1
    await RisingEdge(dut.clk)
    for _ in range(3):
        await cycle(dut, sel=3)


@cocotb.test()
async def test_router_host_protocol(dut):
    cocotb.start_soon(Clock(dut.clk, PERIOD_NS, unit="ns").start())
    await reset(dut)
    assert int(dut.uio_oe.value) == 0xC0
    assert await status(dut) == STATUS_IDLE

    # Preasserted OUT_READY on an empty output does nothing: no valid byte,
    # uo shows the status byte.
    s = await cycle(dut, sel=0, out_ready=1)
    assert s["out_valid"] == 0 and s["uo"] == STATUS_IDLE

    # One byte per input to a distinct output, then read each output.
    route = ((0, 1, 0xA5), (1, 2, 0x3C), (2, 0, 0x5A))
    for src, dest, byte in route:
        assert await write(dut, src, dest, byte)
    for _, dest, byte in route:
        assert await read(dut, dest) == byte

    # Order through FIFO wraparound (depth 2 in, depth 2 out).
    seq = [0x11, 0x22, 0x33, 0x44, 0x55, 0x66]
    got = []
    for byte in seq:
        assert await write(dut, 0, 2, byte)
        got.append(await read(dut, 2))
    assert got == seq

    # Backpressure: input 0 can place four bytes toward unread output 1.
    # The fifth offer is refused and withdrawn (never wait for IN_READY
    # without a bound); reading output 1 frees space and the retry succeeds.
    burst = [0x81, 0x82, 0x83, 0x84]
    for byte in burst:
        assert await write(dut, 0, 1, byte, tries=4)
    for _ in range(3):
        await cycle(dut, sel=3)
    assert await status(dut) == NOT_EMPTY(1) | IN_FULL(0)
    assert not await write(dut, 0, 1, 0x85)
    assert await read(dut, 1) == 0x81
    assert await write(dut, 0, 1, 0x85, tries=4)
    # Consecutive reads, OUT_READY held high with SEL = 1.
    assert [await read(dut, 1) for _ in range(4)] == [0x82, 0x83, 0x84, 0x85]
    assert await status(dut) == STATUS_IDLE

    # Contention: inputs 1 and 2 both wait for output 0. Round-robin
    # arbitration must alternate between them once both are waiting.
    for byte in (0xB1, 0xB2, 0xB3, 0xB4):
        assert await write(dut, 1, 0, byte, tries=4)
    for byte in (0xC1, 0xC2):
        assert await write(dut, 2, 0, byte, tries=4)
    order = [await read(dut, 0) for _ in range(6)]
    assert order[:2] == [0xB1, 0xB2], order
    tail = [b >> 4 for b in order[2:]]
    assert sorted(order[2:]) == [0xB3, 0xB4, 0xC1, 0xC2], order
    assert all(a != b for a, b in zip(tail, tail[1:])), f"arbitration not alternating: {order}"
    assert await status(dut) == STATUS_IDLE

    # Reset during traffic discards buffered bytes.
    assert await write(dut, 2, 0, 0xEE)
    assert await write(dut, 1, 0, 0xDD)
    assert await status(dut) != STATUS_IDLE
    await reset(dut, probe=True)
    assert await status(dut) == STATUS_IDLE
    s = await cycle(dut, sel=0, out_ready=1)
    assert s["out_valid"] == 0

    # Normal operation after the reset.
    assert await write(dut, 1, 0, 0x42)
    assert await read(dut, 0) == 0x42
    assert await status(dut) == STATUS_IDLE
