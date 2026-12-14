#!/usr/bin/env bash
# sweep.sh - every LibreLane run of Lab Assignment 3, Parts A-C, then results.csv.
# Run from the lab3 folder, inside the LibreLane environment:   bash sweep.sh
# Each run gets its own config file in configs/ (kept, so any run can be repeated alone);
# --design-dir . keeps runs/ and every dir:: path relative to this folder.
#
# Parts A-C complete: 9 + 1 + 12 = 22 runs, with exactly the run tags of the handout.
set -u
mkdir -p configs

# run <tag> <base config> [KEY=JSON-value ...]
# copies the base config, changes the given keys, and runs it with --run-tag <tag>
#   example: run C_clk40 config.json "CLOCK_PERIOD=40"
#   a string value needs its JSON quotes: "RT_MAX_LAYER=\"met4\""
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

# p N WIDTH FULL_OUT: the SYNTH_PARAMETERS argument for run
p() { printf 'SYNTH_PARAMETERS=["N=%s","WIDTH=%s","FULL_OUT=%s"]' "$1" "$2" "$3"; }

# Part A: growth with the parameters (synthesis and pre-layout timing only)
for n in 2 3 4 5; do run "A_N${n}_W8" config_synth.json "$(p $n 8 0)"; done
run A_N3_W4      config_synth.json "$(p 3 4 0)"     # W: 4, 16, 32 (N = 3)
run A_N3_W16     config_synth.json "$(p 3 16 0)"
run A_N3_W32     config_synth.json "$(p 3 32 0)"
run A_N3_W8_full config_synth.json "$(p 3 8 1)"     # FULL_OUT = 1
run A_N4_W16     config_synth.json "$(p 4 16 0)"

# Part B: the baseline through the whole flow
run B_base config.json                              # config.json exactly as given

# Part C: one setting at a time, everything else as in config.json
for t in 40 15 10 7 5; do run "C_clk${t}"  config.json "CLOCK_PERIOD=${t}"; done
for u in 20 40 60 70;  do run "C_util${u}" config.json "FP_CORE_UTIL=${u}"; done
for l in met4 met3 met2; do run "C_${l}"   config.json "RT_MAX_LAYER=\"${l}\""; done

python3 collect.py runs > results.csv
echo "results.csv written: $(($(wc -l < results.csv) - 1)) runs"
