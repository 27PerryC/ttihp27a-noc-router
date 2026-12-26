/*
 * Copyright (c) 2026 Carson Perry
 * SPDX-License-Identifier: Apache-2.0
 *
 * Thin Tiny Tapeout top for the S1 router configuration (CK-3 staging).
 * All logic is in the frozen F5 sources tt_um.v, router_core.v, rt_rr_arb.v
 * and rt_fifo.v. S1: HS=0 (direct handshake), OUT_DEPTH=2, PL_RST=0, GEN_EN=0,
 * ARB=0. ena and uio_in[7:6] are unused by design.
 */

`default_nettype none

module tt_um_carson_perry_noc_router (
    input  wire [7:0] ui_in,    // ingress payload
    output wire [7:0] uo_out,   // egress payload when out_valid, else status
    input  wire [7:0] uio_in,   // [1:0] dest, [3:2] selector, [4] in_valid, [5] out_ready
    output wire [7:0] uio_out,  // [6] in_ready, [7] out_valid, others 0
    output wire [7:0] uio_oe,   // constant 8'hC0
    input  wire       ena,      // unused
    input  wire       clk,
    input  wire       rst_n
);

  tt_um #(.HS(0), .OUT_DEPTH(2), .PL_RST(0), .GEN_EN(0), .ARB(0)) router (
      .ui_in(ui_in), .uo_out(uo_out), .uio_in(uio_in), .uio_out(uio_out),
      .uio_oe(uio_oe), .ena(ena), .clk(clk), .rst_n(rst_n));

endmodule

`default_nettype wire
