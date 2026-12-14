// matrix_vector_multiplier.v - NxN matrix times Nx1 vector (Lab Assignment 3)
//
// Computes C = A * B, one multiply-accumulate per clock cycle:
//   on a rising edge with ena = 1 (while idle) it copies A and B into internal registers,
//   then runs C[i] = C[i] + A[i][k] * B[k] for i, k = 0 .. N-1 (N*N cycles),
//   then puts C on vector_c and raises done for one cycle.
// All numbers are signed (two's complement). Element (row, col) of A is
// matrix_a[(row*N + col)*WIDTH +: WIDTH]; element i of B is vector_b[i*WIDTH +: WIDTH].
//
// Parameters (set them in config.json with SYNTH_PARAMETERS, never by editing this file):
//   N        matrix size, N >= 2
//   WIDTH    bits per element of A and B
//   FULL_OUT 0: each C[i] keeps only its low WIDTH bits (it wraps around, like 8-bit
//               integer arithmetic in C);
//            1: each C[i] has the full accumulator width, 2*WIDTH + clog2(N) bits.
//
// Based on the Fall 2025 Lab 3 baseline. Do not modify this file.
module matrix_vector_multiplier #(
    parameter N        = 3,
    parameter WIDTH    = 8,
    parameter FULL_OUT = 0
)(
    input  wire                        clk,
    input  wire                        rst_n,     // asynchronous, active-low reset
    input  wire                        ena,       // start a multiplication

    input  wire signed [N*N*WIDTH-1:0] matrix_a,  // A, flattened row by row
    input  wire signed [N*WIDTH-1:0]   vector_b,  // B

    output reg  signed [N*(FULL_OUT ? 2*WIDTH+$clog2(N) : WIDTH)-1:0] vector_c,  // C
    output reg                         done       // high for one cycle when C is ready
);

    // --- INTERNAL PARAMETERS ---
    localparam CNT_WIDTH   = $clog2(N);                  // bits of the loop counters i, k
    localparam ACCUM_WIDTH = (2 * WIDTH) + $clog2(N);    // a product has 2*WIDTH bits; N of them add clog2(N)
    localparam OUT_WIDTH   = FULL_OUT ? ACCUM_WIDTH : WIDTH;

    // --- INTERNAL STORAGE ---
    reg signed [WIDTH-1:0]       mat_a [0:N-1][0:N-1];
    reg signed [WIDTH-1:0]       vec_b [0:N-1];
    reg signed [ACCUM_WIDTH-1:0] vec_c_internal [0:N-1];

    // --- FSM AND COUNTERS ---
    reg [1:0] state;
    localparam STATE_IDLE    = 2'b00;
    localparam STATE_LOAD    = 2'b01;
    localparam STATE_COMPUTE = 2'b10;
    localparam STATE_DONE    = 2'b11;

    reg [CNT_WIDTH-1:0] i, k;     // row and inner-product counters
    integer row, col;             // loop variables for loading and storing (no hardware)

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state <= STATE_IDLE;
            done  <= 1'b0;
            i     <= 0;
            k     <= 0;
        end else begin
            case (state)
                STATE_IDLE: begin
                    done <= 1'b0;
                    if (ena)
                        state <= STATE_LOAD;
                end

                STATE_LOAD: begin
                    // copy the inputs into the internal registers (loops are unrolled)
                    for (row = 0; row < N; row = row + 1) begin
                        for (col = 0; col < N; col = col + 1)
                            mat_a[row][col] <= matrix_a[(row*N+col)*WIDTH +: WIDTH];
                        vec_b[row] <= vector_b[row*WIDTH +: WIDTH];
                        vec_c_internal[row] <= 0;
                    end
                    i <= 0;
                    k <= 0;
                    state <= STATE_COMPUTE;
                end

                STATE_COMPUTE: begin
                    // one multiply-accumulate per cycle: C[i] = C[i] + A[i][k] * B[k]
                    vec_c_internal[i] <= vec_c_internal[i] + (mat_a[i][k] * vec_b[k]);
                    if (k == N-1) begin
                        k <= 0;
                        if (i == N-1) begin
                            i <= 0;
                            state <= STATE_DONE;
                        end else
                            i <= i + 1;
                    end else
                        k <= k + 1;
                end

                STATE_DONE: begin
                    for (row = 0; row < N; row = row + 1)
                        vector_c[row*OUT_WIDTH +: OUT_WIDTH] <= vec_c_internal[row][OUT_WIDTH-1:0];
                    done  <= 1'b1;
                    state <= STATE_IDLE;
                end

                default: state <= STATE_IDLE;
            endcase
        end
    end

endmodule
