// dot_product_pipemax.v - fully pipelined dot product (Lab Assignment 4, Part A)
//
//   result = a[0]*b[0] + a[1]*b[1] + ... + a[N-1]*b[N-1]      (all signed)
//
// Architecture:
//   - Stage 0: Input registers (a_reg, b_reg; no reset)
//   - Stage 1: N signed WxW multipliers -> product registers (prod_reg[0:N-1]; no reset)
//   - Stages 2 .. log2(N)+1: Pipelined binary adder tree (registered after every level; no reset)
//   - Final tree level register IS result (no extra output register row).
//   - Control: (log2(N)+2)-bit valid shift register (async active-low reset only here).
// Latency = log2(N) + 2 cycles (4 for N=4, 5 for N=8), Interval = 1 cycle (in_ready = 1'b1).
module dot_product_pipemax #(
    parameter N = 4,                        // elements per vector (power of 2, N >= 2)
    parameter W = 8                         // bits per element
) (
    input  wire                            clk,
    input  wire                            rst_n,      // asynchronous, active low
    input  wire                            in_valid,
    output wire                            in_ready,
    input  wire        [N*W-1:0]           a_vec,
    input  wire        [N*W-1:0]           b_vec,
    output wire                            out_valid,
    output wire signed [2*W+$clog2(N)-1:0] result
);
    localparam LEVELS = $clog2(N);
    localparam RW     = 2*W + LEVELS;
    localparam STAGES = LEVELS + 2;         // input + prod + LEVELS tree stages

    assign in_ready = 1'b1;

    // Control valid shift chain (async active-low reset only here)
    reg [STAGES-1:0] v_pipe;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            v_pipe <= {STAGES{1'b0}};
        else
            v_pipe <= {v_pipe[STAGES-2:0], in_valid};
    end
    assign out_valid = v_pipe[STAGES-1];

    // Stage 0: unconditional input registers (no reset on datapath)
    reg [N*W-1:0] a_reg, b_reg;
    always @(posedge clk) begin
        a_reg <= a_vec;
        b_reg <= b_vec;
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

        // Stages 2 .. LEVELS+1: pipelined balanced binary adder tree (no reset)
        for (l = 0; l < LEVELS; l = l + 1) begin : lvl
            localparam CNT = N >> (l + 1);
            localparam IW  = 2*W + l;       // input operand width
            localparam OW  = 2*W + l + 1;   // output sum width (+1 bit)
            reg signed [OW-1:0] s_reg [0:CNT-1];

            for (j = 0; j < CNT; j = j + 1) begin : gen_add
                if (l == 0) begin : base
                    always @(posedge clk) begin
                        s_reg[j] <= {prod_reg[2*j][IW-1], prod_reg[2*j]} +
                                    {prod_reg[2*j+1][IW-1], prod_reg[2*j+1]};
                    end
                end else begin : tree
                    always @(posedge clk) begin
                        s_reg[j] <= {lvl[l-1].s_reg[2*j][IW-1], lvl[l-1].s_reg[2*j]} +
                                    {lvl[l-1].s_reg[2*j+1][IW-1], lvl[l-1].s_reg[2*j+1]};
                    end
                end
            end
        end
    endgenerate

    // Final tree level register IS result (no extra FF row)
    assign result = lvl[LEVELS-1].s_reg[0];
endmodule
