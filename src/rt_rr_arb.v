// Cyclic priority with a held winner until the stage accepts.
module rt_rr_arb #(parameter N=3) (
    input clk, rst_s_n, input [N-1:0] req, input accept,
    output [N-1:0] gnt, output gnt_any);
    localparam AW = $clog2(N);
    reg [AW-1:0] ptr;
    reg [N-1:0] held;
    wire [N-1:0] upper = req & ({N{1'b1}} << ptr);
    wire [N-1:0] eligible = |upper ? upper : req;
    assign gnt = |held ? held : (eligible & -eligible);
    assign gnt_any = |gnt;
    integer k;
    always @(posedge clk or negedge rst_s_n)
        if (!rst_s_n) begin
            ptr <= 0;
            held <= 0;
        end else begin
            held <= accept ? 0 : gnt;
            if (accept)
                for (k=0;k<N;k=k+1)
                    if (gnt[k]) ptr <= k==N-1 ? 0 : k+1;
        end
`ifdef MONITOR
    always @(posedge clk) if (rst_s_n) begin
        if ((gnt & (gnt-1'b1)) || (gnt & ~req)) $fatal(1,"A6");
        if (gnt_any !== (|req)) $fatal(1,"A7");
        if (|held && gnt !== held) $fatal(1,"A8");
    end
`endif
endmodule
