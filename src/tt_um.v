// Option C. Host may withdraw an unaccepted offer. Selector 3 polls status.
module tt_um #(parameter HS=0, OUT_DEPTH=2, PL_RST=0, GEN_EN=0, ARB=0) (
    input [7:0] ui_in, output [7:0] uo_out, input [7:0] uio_in,
    output [7:0] uio_out, uio_oe, input ena, clk, rst_n);
    reg [1:0] sync_reset;
    always @(posedge clk or negedge rst_n)
        if (!rst_n) sync_reset <= 0;
        else sync_reset <= {sync_reset[0],1'b1};
    wire rst_s_n = sync_reset[1];
    wire [1:0] sel = uio_in[3:2];
    wire [2:0] port = 3'b001 << sel;
    wire [2:0] full, full_next, full_without_pop, empty, empty_next;
    wire [23:0] heads, heads_next;
    wire err, err_next, ready, valid;
    wire [7:0] status = {1'b0,err,full,~empty};
    wire [7:0] status_next = {1'b0,err_next,full_next,~empty_next};
    wire [2:0] in_push = port & {3{ready && uio_in[4]}};
    wire [2:0] out_pop = port & {3{valid && uio_in[5]}};
    assign uio_oe = 8'hc0;
    assign uio_out = {valid,ready,6'b0};
    router_core #(.OUT_DEPTH(OUT_DEPTH),.PL_RST(PL_RST),.GEN_EN(GEN_EN),.ARB(ARB)) core(
        clk,rst_s_n,in_push,ui_in,uio_in[1:0],full,full_next,out_pop,
        heads,heads_next,empty,empty_next,err,err_next,full_without_pop);

    generate if (HS==0) begin: direct
        assign ready = rst_s_n && |(port & ~full);
        assign valid = rst_s_n && |(port & ~empty);
        assign uo_out = valid ? heads[sel*8+:8] : status;
    end else if (HS==1 || HS==2) begin: registered
        reg [1:0] sel_q;
        reg rdy_q, vld_q;
        reg [7:0] uo_q;
        wire match = sel==sel_q && sel!=3;
        wire will_show = |(port & ~empty_next);
        // Conservative trial cannot rely on a simultaneous input pop.
        wire [2:0] blocked = HS==2 ? full_without_pop : full_next;
        always @(posedge clk or negedge rst_s_n)
            if (!rst_s_n) begin
                sel_q <= 3;
                rdy_q <= 0;
                vld_q <= 0;
                uo_q <= 0;
            end else begin
                sel_q <= sel;
                rdy_q <= |(port & ~blocked);
                vld_q <= will_show;
                uo_q <= will_show ? heads_next[sel*8+:8] : status_next;
            end
        assign ready = match && rdy_q;
        assign valid = match && vld_q;
        assign uo_out = uo_q;
    end else unsupported_handshake stop();
    endgenerate
endmodule
