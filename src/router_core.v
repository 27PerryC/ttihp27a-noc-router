module router_core #(parameter P=3, W=8, DW=2, IN_DEPTH=2, OUT_DEPTH=2,
                     ARB=0, GEN_EN=0, PL_RST=0) (
    input clk, rst_s_n, input [P-1:0] in_push, input [W-1:0] in_data,
    input [DW-1:0] in_dest, output [P-1:0] in_full, in_full_next,
    input [P-1:0] out_pop, output [P*W-1:0] out_head, out_head_next,
    output [P-1:0] out_empty, out_empty_next, output reg err, output err_next,
    output [P-1:0] in_full_without_pop);

    wire [P-1:0] in_empty, in_pop, out_full, accept;
    wire [P*P-1:0] requests, grants;
    wire [P*W-1:0] data_bus;
    wire invalid = in_dest >= P;
    assign err_next = err | (invalid && |in_push);
    always @(posedge clk or negedge rst_s_n)
        if (!rst_s_n) err <= 0;
        else err <= err_next;

    genvar i,j;
    generate
    if (GEN_EN!=0 || ARB!=0 || P<2 || P>4 || DW<$clog2(P) ||
        W<4 || W>16 || IN_DEPTH<1 || IN_DEPTH>4 || OUT_DEPTH<1 || OUT_DEPTH>4)
        unsupported_configuration stop();
    for (i=0;i<P;i=i+1) begin: ingress
        wire [W+DW-1:0] front;
        wire [P-1:0] taken;
        rt_fifo #(W+DW,IN_DEPTH,0,PL_RST) fifo(
            .clk(clk),.rst_s_n(rst_s_n),.push(in_push[i] && !invalid),
            .din({in_dest,in_data}),.pop(in_pop[i]),.head(front),
            .empty(in_empty[i]),.full(in_full[i]),.full_next(in_full_next[i]),
            .head_next(),.empty_next(),.full_without_pop(in_full_without_pop[i]));
        assign data_bus[i*W+:W] = front[W-1:0];
        for (j=0;j<P;j=j+1) begin: decode
            assign requests[j*P+i] = !in_empty[i] && front[W+:DW]==j;
            assign taken[j] = grants[j*P+i] && accept[j];
        end
        assign in_pop[i] = |taken;
`ifdef MONITOR
        always @(posedge clk) if (rst_s_n) begin
            if ((taken & (taken-1'b1)) != 0) $fatal(1,"A10 multiple accepts");
            if (invalid && fifo.push) $fatal(1,"A14 invalid enqueue");
        end
`endif
    end
    for (j=0;j<P;j=j+1) begin: egress
        wire any;
        wire [P-1:0] win = grants[j*P+:P];
        rt_rr_arb #(P) arb(clk,rst_s_n,requests[j*P+:P],accept[j],grants[j*P+:P],any);
        assign accept[j] = any && (!out_full[j] || out_pop[j]);
        reg [W-1:0] selected;
        integer k;
        always @* begin
            selected = 0;
            for (k=0;k<P;k=k+1)
                selected = selected | ({W{win[k]}} & data_bus[k*W+:W]);
        end
        rt_fifo #(W,OUT_DEPTH,1,PL_RST) stage(
            .clk(clk),.rst_s_n(rst_s_n),.push(accept[j]),.pop(out_pop[j]),
            .din(selected),.head(out_head[j*W+:W]),.empty(out_empty[j]),
            .full(out_full[j]),.head_next(out_head_next[j*W+:W]),
            .empty_next(out_empty_next[j]),.full_next());
    end
    endgenerate
endmodule
