#!/usr/bin/env bash
# gls.sh <run tag> - gate-level simulation of a run's final netlist with tb_dot.v (Lab Assignment 4)
#   bash gls.sh B_pipemax_10            (inside the LibreLane environment, from the lab4 folder)
# The netlist was synthesized with N=4, W=8: the testbench must use the same values (its defaults).
set -eu
tag=${1:?usage: bash gls.sh <run tag>}
nl=$(ls runs/$tag/final/nl/*.nl.v)
design=$(basename "$nl" .nl.v)
lib=$(ls -d ~/.ciel/ciel/sky130/versions/*/sky130A/libs.ref/sky130_fd_sc_hd/verilog | head -1)
iverilog -g2012 -DGLS -DFUNCTIONAL -DUNIT_DELAY=#1 -DDUT=$design -o gls_$tag \
  tb_dot.v "$nl" "$lib/primitives.v" "$lib/sky130_fd_sc_hd.v" 2>&1 | grep -iv warning || true
vvp -n gls_$tag | grep '^\[DOT\]' | tee gls_$tag.log
rm -f gls_$tag
