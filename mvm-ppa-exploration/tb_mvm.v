// tb_mvm.v - self-checking testbench for matrix_vector_multiplier (Lab Assignment 3)
//
// Works for any N, WIDTH and FULL_OUT; set them on the command line, e.g.
//     iverilog -P tb_mvm.N=4 -P tb_mvm.WIDTH=16 -o sim tb_mvm.v src/matrix_vector_multiplier.v
//     vvp -n sim
// Runs four jobs (counting, identity, extreme values, mixed) and compares every C[i] with
// the exact result, wrapped to the output width. Prints one [MVM] line per job and a summary.
`timescale 1ns/1ps
module tb_mvm;
  parameter N = 3, WIDTH = 8, FULL_OUT = 0;
  localparam OW = FULL_OUT ? 2*WIDTH + $clog2(N) : WIDTH;   // bits per output element

  reg clk = 1'b0, rst_n = 1'b0, ena = 1'b0;
  reg  signed [N*N*WIDTH-1:0] matrix_a;
  reg  signed [N*WIDTH-1:0]   vector_b;
  wire signed [N*OW-1:0]      vector_c;
  wire                        done;

  matrix_vector_multiplier #(.N(N), .WIDTH(WIDTH), .FULL_OUT(FULL_OUT)) dut (
    .clk(clk), .rst_n(rst_n), .ena(ena),
    .matrix_a(matrix_a), .vector_b(vector_b), .vector_c(vector_c), .done(done));

  always #5 clk = ~clk;

  integer r, c, job, errors, failed_jobs, cycles, latency;
  reg signed [63:0] acc, got, want;
  reg [31:0] lfsr;

  // the element value of each job (WIDTH bits are taken from it, so it wraps like the hardware)
  function [63:0] a_val(input integer job, input integer r, input integer c);
    case (job)
      0: a_val = r*N + c + 1;                                     // counting
      1: a_val = (r == c);                                        // identity
      2: a_val = ((r + c) % 2) ? -(64'sd1 <<< (WIDTH-1)) : (64'sd1 <<< (WIDTH-1)) - 1;  // max / min
      default: a_val = {lfsr[15:0], lfsr[31:16]} ^ (r*7919 + c*104729);  // mixed
    endcase
  endfunction
  function [63:0] b_val(input integer job, input integer k);
    case (job)
      0: b_val = 2*k - 3;
      1: b_val = 5*k - 7;
      2: b_val = (k % 2) ? (64'sd1 <<< (WIDTH-1)) - 1 : -(64'sd1 <<< (WIDTH-1));
      default: b_val = lfsr ^ (k*65537);
    endcase
  endfunction

  initial begin
    failed_jobs = 0;
    lfsr = 32'h1F2E3D4C;
    #12 rst_n = 1'b1;
    for (job = 0; job < 4; job = job + 1) begin
      for (r = 0; r < N; r = r + 1) begin
        for (c = 0; c < N; c = c + 1) matrix_a[(r*N+c)*WIDTH +: WIDTH] = a_val(job, r, c);
        vector_b[r*WIDTH +: WIDTH] = b_val(job, r);
      end
      @(negedge clk) ena = 1'b1;
      @(negedge clk) ena = 1'b0;                 // ena was seen at the rising edge in between
      cycles = 0;
      while (!done && cycles < 4*N*N + 20) begin
        @(posedge clk); #1 cycles = cycles + 1;
      end
      latency = cycles + 1;                      // count the edge that accepted ena
      errors = 0;
      for (r = 0; r < N; r = r + 1) begin
        acc = 0;
        for (c = 0; c < N; c = c + 1)
          acc = acc + $signed(matrix_a[(r*N+c)*WIDTH +: WIDTH]) * $signed(vector_b[c*WIDTH +: WIDTH]);
        want = acc << (64 - OW) >>> (64 - OW);   // wrap to OW bits, keep the sign
        got  = $signed(vector_c[r*OW +: OW]);
        if (!done || got !== want) errors = errors + 1;
      end
      $display("[MVM] job=%0d N=%0d WIDTH=%0d FULL_OUT=%0d done=%b latency=%0d wrong=%0d",
               job, N, WIDTH, FULL_OUT, done, latency, errors);
      if (errors) failed_jobs = failed_jobs + 1;
      lfsr = {lfsr[30:0], lfsr[31] ^ lfsr[21] ^ lfsr[1] ^ lfsr[0]};
      repeat (3) @(posedge clk);
    end
    if (failed_jobs == 0) $display("[MVM] PASS: 4 of 4 jobs correct");
    else                  $display("[MVM] FAIL: %0d of 4 jobs wrong", failed_jobs);
    $finish;
  end
endmodule
