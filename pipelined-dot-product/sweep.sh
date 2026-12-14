#!/usr/bin/env bash
# sweep.sh - every LibreLane run of Lab Assignment 4, Parts B and C, then results.csv.
# Run from the lab4 folder, inside the LibreLane environment:   bash sweep.sh
# Each run gets its own config file in configs/ (kept, so any run can be repeated alone);
# --design-dir . keeps runs/ and every dir:: path relative to this folder.
#
# Complete the TODO parts. Use exactly the run tags of the handout. Do not change the helpers.
set -u
mkdir -p configs

# run <tag> <base config> [KEY=JSON-value ...]
# copies the base config, changes the given keys, and runs it with --run-tag <tag>
#   example: run S_par_7.2 config.json $(v par) "CLOCK_PERIOD=7.2"
#   a string value needs its JSON quotes: "DESIGN_NAME=\"dot_product_par\""
run() {
  local tag=$1 base=$2; shift 2
  python3 - "$base" "configs/$tag.json" "$@" <<'PY'
import json, sys
cfg = json.load(open(sys.argv[1]))
for kv in sys.argv[3:]:
    k, v = kv.split('=', 1)
    cfg[k] = json.loads(v)
json.dump(cfg, open(sys.argv[2], 'w'), indent=2)
PY
  echo "=== $tag"
  librelane --design-dir . "configs/$tag.json" --run-tag "$tag" --overwrite > "configs/$tag.log" 2>&1
  echo "    exit code $?"
}
# v <version>: the two settings that select a version (seq, par, pipe2, pipemax)
v() { echo "DESIGN_NAME=\"dot_product_$1\" VERILOG_FILES=\"dir::src/dot_product_$1.v\""; }
# get <tag> <column>: one value of a finished run, as collect.py reads it
#   example: get B_par setup_ws_tt_ns       get S_par_7.2 status
get() { python3 -c "import sys; sys.path.insert(0, '.'); import collect; print(collect.one_run('runs/$1')['$2'])"; }
# find_min <version>: Part C for one version (needs its B_<version> run): the smallest passing
# clock period, to 0.1 ns, at most 6 runs, tags S_<version>_<period>
up() { python3 -c "import math; print(math.ceil(round(($1) * 10, 6)) / 10)"; }   # round up to 0.1
find_min() {
  local a=$1 t n try best=""
  t=$(up "10 - $(get B_$a setup_ws_tt_ns)")                  # first estimate: from the B run
  for try in 1 2 3 4 5 6; do
    run "S_${a}_$t" config.json $(v $a) "CLOCK_PERIOD=$t"
    if [ "$(get S_${a}_$t status)" = pass ]; then
      best=$t
      n=$(up "$t - $(get S_${a}_$t setup_ws_tt_ns)")           # estimate again from this run
      python3 -c "import sys; sys.exit(0 if $t - $n >= 0.2 - 1e-9 else 1)" || break
      t=$n                                                     # at least 0.2 ns better: go on
    else
      t=$(python3 -c "print(round($t + 0.1, 1))")             # failed: 0.1 ns slower
      [ "$t" = "$best" ] && break                              # ... is the period that passed
    fi
  done
  echo "    $a: smallest passing period ${best:-none} ns"
}

# Part B: every version through the whole flow at 10 ns
run B_seq     config.json $(v seq)
run B_par     config.json $(v par)
run B_pipe2   config.json $(v pipe2)
run B_pipemax config.json $(v pipemax)

# Synthesis-only run of Pipe-max at N=8
run B_pipemax_N8 config_synth.json $(v pipemax) 'SYNTH_PARAMETERS=["N=8","W=8"]'

# Part C: smallest passing clock period of each version, to 0.1 ns
find_min seq
find_min par
find_min pipe2
find_min pipemax

python3 collect.py runs > results.csv
echo "results.csv written: $(($(wc -l < results.csv) - 1)) runs"