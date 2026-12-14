#!/usr/bin/env bash
# challenge.sh - Part D helper for Lab 3 (your own tool: NOT one of the four submitted files).
# Run from the lab3 folder, inside the LibreLane environment.
#
#   bash challenge.sh default                     # reference: config.json with N=4, 10 ns, nothing else changed
#   bash challenge.sh util 50 55 60 65            # one run per FP_CORE_UTIL value (tags D_util50 ...)
#   bash challenge.sh try <name> KEY=JSON ...     # any combination, tag D_<name>, e.g.
#        bash challenge.sh try u60_nopad FP_CORE_UTIL=60 GPL_CELL_PADDING=0 DPL_CELL_PADDING=0
#        bash challenge.sh try abs1 'FP_SIZING="absolute"' 'DIE_AREA=[0,0,100,100]' 'CORE_AREA=[5,5,95,95]'
#   bash challenge.sh report                      # table of every D_* run: status, die area, antenna/LVS/DRC
#   bash challenge.sh export <name>               # check the rules, write config_challenge.json from D_<name>
#
# Only the keys the handout allows can be set; the design and the clock are fixed here.
set -u
mkdir -p configs
ALLOWED="FP_CORE_UTIL FP_ASPECT_RATIO FP_SIZING DIE_AREA CORE_AREA PL_TARGET_DENSITY_PCT GPL_CELL_PADDING DPL_CELL_PADDING RT_MAX_LAYER"
export ALLOWED

# mk <name> [KEY=JSON ...]: configs/D_<name>.json = config.json + the challenge design + the overrides
mk() {
  local name=$1; shift
  python3 - "configs/D_$name.json" "$@" <<'PY'
import json, os, sys
allowed = os.environ['ALLOWED'].split()
cfg = json.load(open('config.json'))
cfg['SYNTH_PARAMETERS'] = ['N=4', 'WIDTH=8', 'FULL_OUT=0']
cfg['CLOCK_PERIOD'] = 10
for kv in sys.argv[2:]:
    k, v = kv.split('=', 1)
    if k not in allowed:
        sys.exit(f'refused: {k} is not one of the keys Part D allows')
    cfg[k] = json.loads(v)
json.dump(cfg, open(sys.argv[1], 'w'), indent=2)
PY
}

# go <name> [KEY=JSON ...]: make the config and run the whole flow with tag D_<name>
go() {
  local name=$1
  mk "$@" || return 1
  echo "=== D_$name"
  librelane --design-dir . "configs/D_$name.json" --run-tag "D_$name" --overwrite > "configs/D_$name.log" 2>&1
  echo "    exit code $?"
}

report() {
  python3 - <<'PY'
import glob, re, sys
sys.path.insert(0, '.')
import collect                       # the course's own parser, so the numbers are the graded ones
rows = []
for d in sorted(glob.glob('runs/D_*/')):
    r = collect.one_run(d.rstrip('/'))
    rpt = glob.glob(d + '*-misc-reportmanufacturability/manufacturability.rpt')
    sign = ''
    if rpt:
        lines = [re.sub(r'\s+', ' ', l).strip() for l in open(rpt[0], errors='replace')
                 if re.search(r'antenna|lvs|drc', l, re.I)]
        sign = ' | '.join(lines)[:90]
    g = lambda k: r.get(k, '')           # a run that stopped early has no full-flow columns
    rows.append((float(g('die_area_um2') or 1e99), g('tag'), g('status'), g('die_area_um2'), g('utilization'),
                 g('setup_ws_tt_ns'), g('wirelength_um'), sign))
print(f"{'tag':14}{'status':44}{'die_um2':>9}{'util':>7}{'ws_tt':>8}{'wire':>9}  signoff")
for row in sorted(rows):
    print(f'{row[1]:14}{row[2]:44}{row[3]:>9}{row[4]:>7}{row[5]:>8}{row[6]:>9}  {row[7]}')
print('\nvalid = status pass AND antenna, LVS and DRC all passed in the signoff column; smallest die_um2 wins')
PY
}

export_cfg() {
  local name=$1
  python3 - "configs/D_$name.json" <<'PY'
import json, os, sys
allowed = set(os.environ['ALLOWED'].split())
base = json.load(open('config.json'))
cfg = json.load(open(sys.argv[1]))
bad = [k for k in cfg if k not in base and k not in allowed]
bad += [k for k in base if k in cfg and base[k] != cfg[k] and k not in allowed | {'SYNTH_PARAMETERS', 'CLOCK_PERIOD'}]
assert cfg['SYNTH_PARAMETERS'] == ['N=4', 'WIDTH=8', 'FULL_OUT=0'] and cfg['CLOCK_PERIOD'] == 10, 'design or clock changed'
assert not bad, f'keys not allowed: {bad}'
json.dump(cfg, open('config_challenge.json', 'w'), indent=2)
print('config_challenge.json written; keys changed from config.json:',
      sorted(k for k in cfg if base.get(k) != cfg[k]))
PY
}

case "${1:-}" in
  default) go default ;;
  util)    shift; for u in "$@"; do go "util$u" "FP_CORE_UTIL=$u"; done ;;
  try)     shift; go "$@" ;;
  report)  report ;;
  export)  export_cfg "${2:?usage: bash challenge.sh export <name>}" ;;
  *)       sed -n '2,15p' "$0" ;;
esac
