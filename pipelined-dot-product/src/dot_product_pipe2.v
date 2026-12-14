// dot_product_pipe2.v - 2-stage pipelined dot product (Lab Assignment 4, Part A)
//
//   result = a[0]*b[0] + a[1]*b[1] + ... + a[N-1]*b[N-1]      (all signed)
//
// Architecture:
//   - Stage 0: Input registers (a_reg, b_reg; no reset) + v_in (async reset)
//   - Stage 1: N signed WxW multipliers -> product registers (prod_reg[0:N-1]; no reset) + v_prod (async reset)
//   - Stage 2: log2(N)-level combinational adder tree -> output register (result; no reset) + out_valid (async reset)
// Latency = 3 cycles, Interval = 1 cycle (in_ready = 1'b1).
module dot_product_pipe2 #(
    parameter N = 4,                        // elements per vector (power of 2, N >= 2)
    parameter W = 8                         // bits per element
) (
    input  wire                            clk,
    input  wire                            rst_n,      // asynchronous, active low
    input  wire                            in_valid,
    output wire                            in_ready,
    input  wire        [N*W-1:0]           a_vec,
    input  wire        [N*W-1:0]           b_vec,
    output reg                             out_valid,
    output reg  signed [2*W+$clog2(N)-1:0] result
);
    localparam LEVELS = $clog2(N);
    localparam RW     = 2*W + LEVELS;

    assign in_ready = 1'b1;

    // Stage 0: unconditional input registers (no reset on datapath)
    reg [N*W-1:0] a_reg, b_reg;
    reg           v_in, v_prod;

    always @(posedge clk) begin
        a_reg <= a_vec;
        b_reg <= b_vec;
    end

    // Control valid chain (async active-low reset only here)
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            v_in      <= 1'b0;
            v_prod    <= 1'b0;
            out_valid <= 1'b0;
        end else begin
            v_in      <= in_valid;
            v_prod    <= v_in;
            out_valid <= v_prod;
        end
    end

    // Stage 1: N signed multipliers + product registers (no reset)
    reg signed [2*W-1:0] prod_reg [0:N-1];
    genvar i, l, j;
    generate
        for (i = 0; i < N; i = i + 1) begin : gen_mul
            wire signed [W-1:0] ai = a_reg[i*W +: W];
            wire signed [W-1:0] bi = b_reg[i*W +: W];
            always @(posedge clk) begin
                prod_reg[i] <= ai * bi;
            end
        end

        // Stage 2: combinational balanced binary adder tree (LEVELS levels)
        for (l = 0; l < LEVELS; l = l + 1) begin : lvl
            localparam CNT = N >> (l + 1);
            localparam IW  = 2*W + l;       // input operand width
            localparam OW  = 2*W + l + 1;   // output sum width (+1 bit)
            wire signed [OW-1:0] s [0:CNT-1];

            for (j = 0; j < CNT; j = j + 1) begin : gen_add
                if (l == 0) begin : base
                    assign s[j] = {prod_reg[2*j][IW-1], prod_reg[2*j]} +
                                  {prod_reg[2*j+1][IW-1], prod_reg[2*j+1]};
                end else begin : tree
                    assign s[j] = {lvl[l-1].s[2*j][IW-1], lvl[l-1].s[2*j]} +
                                  {lvl[l-1].s[2*j+1][IW-1], lvl[l-1].s[2*j+1]};
                end
            end
        end
    endgenerate

    // Output result register (no reset)
    always @(posedge clk) begin
        result <= lvl[LEVELS-1].s[0];
    end
endmodule
