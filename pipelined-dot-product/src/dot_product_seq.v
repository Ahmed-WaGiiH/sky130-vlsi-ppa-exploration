// dot_product_seq.v - sequential dot product (Lab Assignment 4 baseline; do not modify)
//
//   result = a[0]*b[0] + a[1]*b[1] + ... + a[N-1]*b[N-1]      (all signed)
//
// One multiplier and one adder, reused for N clock cycles per vector (one MAC per cycle).
// A vector is accepted at a rising edge where in_valid and in_ready are both 1.
// in_ready is 1 while the unit is idle and in the last MAC cycle of a vector, so vectors
// sent back to back are accepted every N cycles and the MAC unit never sits idle.
// out_valid is high for one cycle with the result of each accepted vector, in order.
//
// Element i of a vector is bits [i*W +: W]. Only the control flip-flops have a reset; the
// data registers do not need one (their value matters only when a valid bit says so).
module dot_product_seq #(
    parameter N = 4,                        // elements per vector (N >= 2)
    parameter W = 8                         // bits per element
) (
    input  wire                         clk,
    input  wire                         rst_n,      // asynchronous, active low
    input  wire                         in_valid,
    output wire                         in_ready,
    input  wire        [N*W-1:0]        a_vec,
    input  wire        [N*W-1:0]        b_vec,
    output reg                          out_valid,
    output reg  signed [2*W+$clog2(N)-1:0] result
);
    localparam RW = 2*W + $clog2(N);        // enough bits for N products, no overflow
    localparam CW = $clog2(N);

    reg  [N*W-1:0]       a_reg, b_reg;      // the vector being processed
    reg  signed [RW-1:0] acc;               // running sum
    reg  [CW-1:0]        idx;               // element processed in this cycle
    reg                  busy;

    wire last = busy && (idx == N-1);
    assign in_ready = !busy || last;

    // the element selected by idx, and its product
    wire signed [W-1:0]   a_i  = a_reg[idx*W +: W];
    wire signed [W-1:0]   b_i  = b_reg[idx*W +: W];
    wire signed [2*W-1:0] prod = a_i * b_i;
    wire signed [RW-1:0]  sum  = acc + prod;

    // control: reset only here
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            busy      <= 1'b0;
            idx       <= {CW{1'b0}};
            out_valid <= 1'b0;
        end else begin
            out_valid <= last;
            if (in_valid && in_ready) begin
                busy <= 1'b1;
                idx  <= {CW{1'b0}};
            end else if (last) begin
                busy <= 1'b0;
            end else if (busy) begin
                idx  <= idx + 1'b1;
            end
        end
    end

    // datapath: no reset
    always @(posedge clk) begin
        if (in_valid && in_ready) begin
            a_reg <= a_vec;
            b_reg <= b_vec;
        end
        if (in_valid && in_ready)
            acc <= {RW{1'b0}};
        else if (busy)
            acc <= sum;
        if (last)
            result <= sum;
    end
endmodule
