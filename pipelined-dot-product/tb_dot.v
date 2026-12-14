// tb_dot.v - self-checking testbench for every dot-product version (Lab Assignment 4)
//
// The module under test is chosen with DUT (its name) on the command line:
//     iverilog -g2012 -DDUT=dot_product_par -o sim tb_dot.v src/dot_product_par.v
//     vvp -n sim
// N and W can be changed the same way: -P tb_dot.N=8 -P tb_dot.W=8
// Add -DWAVES to write tb_dot.vcd. For a gate-level netlist add -DGLS (gls.sh does).
//
// It never assumes a latency: every accepted vector (in_valid and in_ready at a rising edge)
// is queued with its exact result, and every out_valid must bring the oldest one, in order.
// Four phases:
//   1. directed vectors (ones, counting, zeros, largest and smallest values)
//   2. one vector alone in an empty unit           -> latency (cycles from accept to out_valid)
//   3. 200 random vectors sent back to back        -> interval (cycles between accepted vectors)
//   4. 200 random vectors with random gaps in in_valid
// Last line: [DOT] PASS or [DOT] FAIL, with the numbers.
`timescale 1ns/1ps
`ifndef DUT
  `define DUT dot_product_seq
`endif
`define STR(x) `"x`"

module tb_dot;
  parameter N = 4, W = 8;
  localparam RW = 2*W + $clog2(N);

  reg  clk = 1'b0, rst_n = 1'b0;
  reg  in_valid = 1'b0;
  wire in_ready;
  reg  [N*W-1:0] a_vec = 0, b_vec = 0;
  wire out_valid;
  wire signed [RW-1:0] result;

`ifdef GLS                                    // a netlist has no parameters left
  `DUT dut (
`else
  `DUT #(.N(N), .W(W)) dut (
`endif
    .clk(clk), .rst_n(rst_n), .in_valid(in_valid), .in_ready(in_ready),
    .a_vec(a_vec), .b_vec(b_vec), .out_valid(out_valid), .result(result));

  always #5 clk = ~clk;                       // 10 ns period in simulation (any period works)

`ifdef WAVES
  initial begin $dumpfile("tb_dot.vcd"); $dumpvars(0, tb_dot); end
`endif

  // ---------------- the exact result ----------------
  function signed [RW-1:0] dot(input [N*W-1:0] a, input [N*W-1:0] b);
    integer i;
    reg signed [W-1:0] ai, bi;
    begin
      dot = 0;
      for (i = 0; i < N; i = i + 1) begin
        ai = a[i*W +: W];
        bi = b[i*W +: W];
        dot = dot + ai * bi;
      end
    end
  endfunction

  // ---------------- scoreboard: checked at every rising edge ----------------
  reg signed [RW-1:0] expq [0:1023];
  integer head = 0, tail = 0, errors = 0, checked = 0, cycle = 0;
  integer accept_cycle = -1, out_cycle = -1, n_accepted = 0;
  integer first_acc = 0, last_acc = 0;

  always @(posedge clk) if (rst_n) begin
    cycle = cycle + 1;
    if (in_valid && in_ready) begin
      expq[tail % 1024] = dot(a_vec, b_vec);
      tail = tail + 1;
      n_accepted = n_accepted + 1;
      accept_cycle = cycle;
      if (n_accepted == 1) first_acc = cycle;
      last_acc = cycle;
    end
    if (out_valid) begin
      out_cycle = cycle;
      if (head == tail) begin
        errors = errors + 1;
        $display("[DOT] ERROR cycle %0d: out_valid with no vector waiting", cycle);
      end else begin
        if (result !== expq[head % 1024]) begin
          errors = errors + 1;
          if (errors <= 10)
            $display("[DOT] ERROR vector %0d: result %0d, expected %0d", head, result, expq[head % 1024]);
        end
        head = head + 1;
        checked = checked + 1;
      end
    end
  end

  // ---------------- driver ----------------
  // send one vector: hold it with in_valid until it is accepted
  task send(input [N*W-1:0] a, input [N*W-1:0] b);
    begin
      @(negedge clk);
      a_vec = a; b_vec = b; in_valid = 1'b1;
      @(posedge clk);
      while (!in_ready) @(posedge clk);
      @(negedge clk);
      in_valid = 1'b0;
    end
  endtask

  // the same, but leaves in_valid high so the next send follows back to back
  task send_b2b(input [N*W-1:0] a, input [N*W-1:0] b);
    begin
      a_vec = a; b_vec = b; in_valid = 1'b1;
      @(posedge clk);
      while (!in_ready) @(posedge clk);
      @(negedge clk);
    end
  endtask

  task drain;                                  // wait until every accepted vector came out
    integer t;
    begin
      t = 0;
      while (head != tail && t < 100*N) begin @(posedge clk); t = t + 1; end
      repeat (2) @(posedge clk);
    end
  endtask

  function [N*W-1:0] fill(input integer kind, input integer seed);
    integer i;
    begin
      for (i = 0; i < N; i = i + 1)
        case (kind)
          0: fill[i*W +: W] = 1;                              // ones
          1: fill[i*W +: W] = i + 1 + seed;                   // counting
          2: fill[i*W +: W] = 0;                              // zeros
          3: fill[i*W +: W] = {1'b0, {(W-1){1'b1}}};          // largest  (+127 for W = 8)
          4: fill[i*W +: W] = {1'b1, {(W-1){1'b0}}};          // smallest (-128 for W = 8)
          5: fill[i*W +: W] = (i % 2) ? {1'b1, {(W-1){1'b0}}} : {1'b0, {(W-1){1'b1}}};
          default: fill[i*W +: W] = $random(seed);
        endcase
    end
  endfunction

  integer k, latency, gaps;
  integer seed = 32'h0D07;
  real interval;
  reg [N*W-1:0] ra, rb;

  initial begin
    #23 rst_n = 1'b1;

    // 1. directed
    send(fill(0, 0), fill(0, 0));
    send(fill(1, 0), fill(1, 3));
    send(fill(2, 0), fill(6, 7));
    send(fill(3, 0), fill(3, 0));
    send(fill(4, 0), fill(4, 0));
    send(fill(3, 0), fill(4, 0));
    send(fill(5, 0), fill(4, 0));
    send(fill(5, 0), fill(5, 0));
    drain;

    // 2. latency of one vector in an empty unit
    out_cycle = -1;
    send(fill(1, 5), fill(1, 9));
    k = accept_cycle;
    drain;
    latency = out_cycle - k;

    // 3. back to back
    n_accepted = 0;
    @(negedge clk);
    for (k = 0; k < 200; k = k + 1) begin
      ra = {$random(seed), $random(seed)};
      rb = {$random(seed), $random(seed)};
      send_b2b(ra, rb);
    end
    in_valid = 1'b0;
    interval = (last_acc - first_acc) / 199.0;
    drain;

    // 4. random gaps
    gaps = 0;
    for (k = 0; k < 200; k = k + 1) begin
      ra = {$random(seed), $random(seed)};
      rb = {$random(seed), $random(seed)};
      send(ra, rb);
      while ($random(seed) % 2) begin @(negedge clk); gaps = gaps + 1; end
    end
    drain;

    if (head != tail) begin
      errors = errors + (tail - head);
      $display("[DOT] ERROR %0d accepted vectors never came out", tail - head);
    end
    $display("[DOT] %s %s N=%0d W=%0d vectors=%0d errors=%0d latency=%0d interval=%.2f",
             (errors == 0 && checked == tail) ? "PASS" : "FAIL", `STR(`DUT), N, W, checked,
             errors, latency, interval);
    $finish;
  end

  initial begin
    #2000000;
    $display("[DOT] FAIL %s timeout: the unit stopped answering", `STR(`DUT));
    $finish;
  end
endmodule
