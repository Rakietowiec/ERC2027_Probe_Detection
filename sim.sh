#!/usr/bin/env bash
# sim.sh - test the probe detector in the Gazebo sim (optional; the model itself is trained with ./probe.sh).
# Runs in WSL 2 (Ubuntu 24.04) with the sim container and MATLAB set up (docs/setup_wsl.md sections 1-8).
# Run ./sim.sh with no arguments for the list of steps. Results of earlier runs: results/sim_tests/README.md
set -euo pipefail

REPO=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
WORK=${KNR_WORK:-$HOME/knr_probe}
LOGS=$HOME/knr_logs                               # where the sim window scripts log (wsl_setup/T1_sim.sh)
SIMDIR=$HOME/Dron_symulacja                       # checkout of the team's sim repo (KNR-PW/Dron_symulacja) that the window scripts run
RUN=${RUN:-}                                      # use a model trained with ./probe.sh (RUN=<name>); empty = model v2
[[ "$RUN" =~ ^[A-Za-z0-9._-]*$ ]] || { echo "RUN may contain only letters, digits, '.', '_' and '-'" >&2; exit 1; }

say()  { printf '\n\033[1;34m== %s\033[0m\n' "$*"; }
ok()   { printf '\033[1;32mOK\033[0m %s\n' "$*"; }
die()  { printf '\033[1;31mSTOP\033[0m %s\n' "$*" >&2; exit 1; }
matlab_path() { echo "${MATLAB:-$(command -v matlab || ls ~/MATLAB/R2026a/bin/matlab ~/bin/matlab 2>/dev/null | head -1 || true)}"; }
mlab() {
  local m; m=$(matlab_path); [ -n "$m" ] && [ -x "$m" ] || die "MATLAB not found (docs/setup_wsl.md section 6, or set MATLAB=/path/to/matlab)"
  CC=/usr/bin/gcc-12 CXX=/usr/bin/g++-12 "$m" -batch "$1"
}
onnx() { if [ -n "$RUN" ]; then echo "$WORK/models/${RUN}_480x640.onnx"; else echo "$REPO/models/probe_obb_v2_480x640.onnx"; fi; }
have_container() { docker container inspect knr_drone_px4 >/dev/null 2>&1; }
sim_ready() { grep -aq "Ready for takeoff" "$LOGS/T1_sim.log" 2>/dev/null && docker exec knr_drone_px4 pgrep -x px4 >/dev/null 2>&1; }
need_matlab() { [ -n "$(matlab_path)" ] || die "MATLAB not found (docs/setup_wsl.md sections 6-8, or set MATLAB=/path/to/matlab)"; }
need_model()  { [ -f "$(onnx)" ] || die "no model at $(onnx) (RUN=<name> ./probe.sh export)"; }

step_check() {
  say "What the sim tests need"
  if [ -n "$(matlab_path)" ]; then ok "MATLAB: $(matlab_path)"; else echo "MISSING MATLAB (docs/setup_wsl.md sections 6-8)"; fi
  if have_container; then ok "sim container knr_drone_px4"
  else echo "MISSING sim container knr_drone_px4 (docs/setup_wsl.md sections 1-5) - needed for start/live, not for offline"; fi
  [ -f "$SIMDIR/scripts/WSL_scripts/run_px4_sim_erc.sh" ] && ok "sim checkout at $SIMDIR" \
    || echo "MISSING sim checkout at $SIMDIR (the team's sim repo; docs/setup_wsl.md section 3) - needed for start/live"
  [ -f "$(onnx)" ] && ok "model: $(onnx)" || echo "MISSING model $(onnx) (RUN=<name> ./probe.sh export)"
  grep -q 4194304 ~/fastdds_udp.xml 2>/dev/null && ok "Fast DDS profile with 4 MB buffers" \
    || echo "MISSING ~/fastdds_udp.xml with 4 MB buffers (wsl_setup/07_matlab_prep.sh): MATLAB would get stale camera images"
}

step_offline() {
  need_matlab; need_model
  say "Recorded sim flyover (data/flyover1): colour detector vs YOLO, scored against the Gazebo truth (no sim needed)"
  local o=$WORK/sim/offline; mkdir -p "$o"
  KNR_OUT="$o" KNR_DETECTOR=colour mlab "run('$REPO/matlab/probes_v2/eval/eval_flyover.m')" > "$o/colour.log" 2>&1 || die "failed: see $o/colour.log"
  KNR_OUT="$o" KNR_DETECTOR=yolo KNR_MODEL="$(onnx)" mlab "run('$REPO/matlab/probes_v2/eval/eval_flyover.m')" > "$o/yolo.log" 2>&1 || die "failed: see $o/yolo.log"
  for d in colour yolo; do echo "--- $d"; grep -q 'v2, level camera' "$o/$d.log" || die "no result block in $o/$d.log"
    sed -n '/v2, level camera/,/^$/p' "$o/$d.log"; done
  ok "logs and maps (eval_flyover*.png) in $o; published: results/sim_tests/level1_offline/"
}

step_start() {
  have_container || die "sim container knr_drone_px4 not found, or Docker not running (docs/setup_wsl.md sections 2-5)"
  command -v powershell.exe >/dev/null || die "powershell.exe not reachable (WSL interop off?): start wsl_setup/T1_sim.sh ... T4_qgc.sh in 4 terminals by hand"
  [ -f "$SIMDIR/scripts/WSL_scripts/run_px4_sim_erc.sh" ] || die "no sim checkout at $SIMDIR (the team's sim repo; docs/setup_wsl.md section 3)"
  local free_gb; free_gb=$(free -g | awk '/Mem:/{print $7}')
  [ "$free_gb" -ge 5 ] || echo "Warning: only ${free_gb} GB free; stop CVAT first (cd ~/cvat && docker compose stop) or the sim may run out of memory."
  bash "$REPO/wsl_setup/stop_sim.sh" >/dev/null 2>&1 || true      # fresh start (Gazebo leaks memory in WSL)
  say "Starting the sim in 4 windows (sim, agent, handler, QGroundControl)"
  mkdir -p "$LOGS"; rm -f "$LOGS/T1_sim.log"
  [[ "$REPO" != *" "* ]] || die "the repo path contains a space ($REPO): move it, e.g. to ~/ERC2027_Probe_Detection"
  for t in T1_sim T2_agent T3_handler T4_qgc; do   # one Windows terminal window per part (cmd.exe start loses the quoted title)
    powershell.exe -NoProfile -Command "Start-Process -FilePath wsl.exe -ArgumentList '-d ${WSL_DISTRO_NAME:?run this inside WSL} -e bash $REPO/wsl_setup/$t.sh'" \
      || die "could not open the $t window: start wsl_setup/$t.sh in a terminal by hand"
    sleep 3
  done
  for i in $(seq 1 60); do sim_ready && { sleep 15; ok "PX4: Ready for takeoff"; return; }; sleep 5; done
  die "PX4 not ready after 5 min: look at the T1 window or $LOGS/T1_sim.log"
}

step_live() {   # ./sim.sh live [yolo|colour] [altitude_m]
  local det=${1:-yolo} alt=${2:-3.5} fh out truth
  [ "$det" = yolo ] || [ "$det" = colour ] || die "detector must be yolo or colour (usage: ./sim.sh live [yolo|colour] [altitude_m])"
  [[ "$alt" =~ ^[0-9]+([.][0-9]+)?$ ]] && awk "BEGIN{exit !($alt >= 1.5 && $alt <= 10)}" || die "altitude must be a number of metres from 1.5 to 10, e.g. 3.5"
  need_matlab; [ "$det" = colour ] || need_model
  sim_ready || die "start the sim first: ./sim.sh start"
  [ "$det" = yolo ] && fh="@(I) detectProbePixelsYolo(I, struct('model', '$(onnx)'))" || fh="@detectProbePixelsColour"
  out=$WORK/sim/live_${det}_${alt}m_$(date +%Y%m%d_%H%M); mkdir -p "$out"
  say "Live mission: detector $det, altitude $alt m (watch the drone in Gazebo; YOLO loads for 2-4 min first)"
  mlab "addpath('$REPO/matlab', '$REPO/matlab/probes_v2'); [p, flight] = detectProbes_v2(struct('detector', $fh, 'scanAlt', $alt, 'saveDir', '$out/frames')); save('$out/result.mat','p','flight'); disp('=== LIVE DONE')" \
     > "$out/mission.log" 2>&1 || true
  grep -aE "frames:|^probe |^WARNING|LIVE DONE|Error" "$out/mission.log" || true
  grep -aq "=== LIVE DONE" "$out/mission.log" || die "mission did not finish: see $out/mission.log"
  say "Proof: boxes, marker, positions per frame, map against the Gazebo truth"
  # the truth is where Gazebo has the probes now (so moved probes are scored right); camera matrix from data/flyover1
  truth=$out/truth; mkdir -p "$truth"; cp "$REPO/data/flyover1/meta.mat" "$truth/"
  if docker exec knr_drone_px4 bash -c 'export GZ_CONFIG_PATH=/usr/share/gz; for p in probe_1 probe_2 probe_3 aruco_liftoff; do echo "## $p"; gz model -m $p -p 2>/dev/null; done' \
       > "$truth/gz_poses.txt" 2>/dev/null && grep -q "Name: probe_3" "$truth/gz_poses.txt"; then
    ok "probe positions read from Gazebo after the flight ($truth/gz_poses.txt)"
  else
    echo "could not read the probe positions from Gazebo: scoring against the default layout in data/flyover1"; truth=$REPO/data/flyover1
  fi
  KNR_FRAMES="$out/frames" KNR_DETECTOR=$det KNR_MODEL="$(onnx)" KNR_OUT="$out/proof" KNR_FLYOVER="$truth" \
     mlab "run('$REPO/matlab/probes_v2/eval/annotate_run.m')" > "$out/proof.log" 2>&1 || die "proof failed: see $out/proof.log"
  cat "$out/proof/summary.txt"
  ok "frames, proof images and map in $out"
  echo "Next flight: ./sim.sh start again first (fresh sim)."
}

step_stop() { have_container || die "sim container knr_drone_px4 not found, or Docker not running"; bash "$REPO/wsl_setup/stop_sim.sh"; rm -f "$LOGS/T1_sim.log"; }

usage() {
cat <<EOF
Probe detector in the Gazebo sim (optional). Model: $(onnx)  (RUN=<name> for a model trained with ./probe.sh)

  ./sim.sh check                what is installed (MATLAB, sim container, model, camera transport fix)
  ./sim.sh offline              recorded flyover: colour vs YOLO against the Gazebo truth (MATLAB only, ~5 min)
  ./sim.sh start                (re)start the sim in 4 windows, wait for "Ready for takeoff"
  ./sim.sh live [yolo|colour] [altitude]   fly the scan mission (default yolo 3.5), then draw the proof
  ./sim.sh stop                 stop the sim

Training and checking the model itself: ./probe.sh
EOF
}

case "${1:-}" in
  check) step_check ;;
  offline) step_offline ;;
  start) step_start ;;
  live) shift; step_live "$@" ;;
  stop) step_stop ;;
  ""|help|-h|--help) usage ;;
  *) usage; die "unknown step '$1'" ;;
esac
