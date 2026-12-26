// Original synchronous FIFO. PT permits replacement on a full pop.
module rt_fifo #(parameter WIDTH=8, DEPTH=2, PT=0, PL_RST=0) (
    input clk, rst_s_n, push, input [WIDTH-1:0] din, input pop,
    output [WIDTH-1:0] head, output empty, full,
    output [WIDTH-1:0] head_next, output empty_next, full_next, full_without_pop);
    localparam AW = DEPTH<=1 ? 1 : $clog2(DEPTH);
    localparam CW = $clog2(DEPTH+1);
    reg [AW-1:0] rd, wr;
    reg [CW-1:0] count;
    wire [CW-1:0] cnt_next = count + push - pop;
    wire [AW-1:0] inc_rd = rd==DEPTH-1 ? 0 : rd+1'b1;
    wire [AW-1:0] inc_wr = wr==DEPTH-1 ? 0 : wr+1'b1;
    wire [WIDTH*DEPTH-1:0] payload;
    assign empty = count==0;
    assign full = count==DEPTH;
    assign empty_next = cnt_next==0;
    assign full_without_pop = full || (push && count==DEPTH-1);
    assign full_next = cnt_next==DEPTH;
    assign head = payload[rd*WIDTH+:WIDTH];
    wire [AW-1:0] next_rd = pop ? inc_rd : rd;
    assign head_next = push && next_rd==wr ? din : payload[next_rd*WIDTH+:WIDTH];
    always @(posedge clk or negedge rst_s_n)
        if (!rst_s_n) begin
            rd <= 0;
            wr <= 0;
            count <= 0;
        end else begin
            count <= cnt_next;
            if (pop) rd <= inc_rd;
            if (push) wr <= inc_wr;
        end

    genvar i;
    generate for (i=0;i<DEPTH;i=i+1) begin: slot
        reg [WIDTH-1:0] payload_q;
        assign payload[i*WIDTH+:WIDTH] = payload_q;
        if (PL_RST) begin
            always @(posedge clk or negedge rst_s_n)
                if (!rst_s_n) payload_q <= 0;
                else if (push && wr==i) payload_q <= din;
        end else begin
            always @(posedge clk)
                if (push && wr==i) payload_q <= din;
        end
    end endgenerate
`ifdef MONITOR
    always @(posedge clk) if (rst_s_n) begin
        if (push && full && !(PT && pop)) $fatal(1,"A1");
        if (pop && empty) $fatal(1,"A2");
        if (cnt_next>DEPTH) $fatal(1,"A3");
    end
`endif
endmodule
