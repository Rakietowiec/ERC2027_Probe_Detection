#!/usr/bin/env bash
# probe.sh - train and check the ERC 2027 probe detector (YOLO26n-OBB, model v2 is the main one).
# Runs in WSL 2 (Ubuntu 24.04). Run ./probe.sh with no arguments for the list of steps. Guide: README.md
# The Gazebo sim tests have their own script: ./sim.sh
set -euo pipefail

REPO=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
WORK=${KNR_WORK:-$HOME/knr_probe}                 # photos, dataset, evaluations, exported models (outside git)
VENV=${YOLO_VENV:-$HOME/yolo-venv}                # Python environment (wsl_setup/15_yolo_env.sh)
RUNS=${YOLO_RUNS:-$HOME/yolo_runs}                # training runs
RUN=${RUN:-}                                      # training run to use; empty = the repo's model v2
EPOCHS=${EPOCHS:-150}                             # v2 recipe: 150 (EPOCHS=3 for a quick check that training works)
BATCH=${BATCH:-16}                                # v2 recipe: 16 (8 or 4 if the GPU runs out of memory)
GH_REPO=Rakietowiec/ERC2027_Probe_Detection
PHOTOS_TAG=probe-photos-v1
PHOTOS_ZIP=knr_probe_photos_v1.zip
PHOTOS_SHA256=8e30d34cf83d7490ee2ff232452a75dd6fd5402edfa631ee6f6d3b853b2e3969
START_WEIGHTS_SHA256=6f51c78197aacda4a33be77294065a9001675fb893f56227a179731b53dbd2b0   # yolo26n-obb.pt that v2 started from
FP=$REPO/data/probe_photos/fingerprints                                                      # checksums of the v2 dataset
PHOTOS=$WORK/photos/knr_probe_photos
DS=$WORK/dataset
RELEASE_URL=https://github.com/$GH_REPO/releases/tag/$PHOTOS_TAG
[[ "$RUN" =~ ^[A-Za-z0-9._-]*$ ]] || { echo "RUN may contain only letters, digits, '.', '_' and '-'" >&2; exit 1; }
[ "$RUN" != v2 ] || { echo "RUN=v2 is reserved for the repo's model: leave RUN empty to use it" >&2; exit 1; }

# ---------- helpers ----------
say()  { printf '\n\033[1;34m== %s\033[0m\n' "$*"; }
ok()   { printf '\033[1;32mOK\033[0m %s\n' "$*"; }
die()  { printf '\033[1;31mSTOP\033[0m %s\n' "$*" >&2; exit 1; }
py()   { [ -x "$VENV/bin/python" ] || die "no Python environment at $VENV: run ./probe.sh setup"; "$VENV/bin/python" "$@"; }
matlab_path() { echo "${MATLAB:-$(command -v matlab || ls ~/MATLAB/R2026a/bin/matlab ~/bin/matlab 2>/dev/null | head -1 || true)}"; }
mlab() {
  local m; m=$(matlab_path); [ -n "$m" ] && [ -x "$m" ] || die "MATLAB not found (docs/setup_wsl.md section 6, or set MATLAB=/path/to/matlab)"
  CC=/usr/bin/gcc-12 CXX=/usr/bin/g++-12 "$m" -batch "$1"
}
weights() { if [ -n "$RUN" ]; then echo "$RUNS/$RUN/weights/best.pt"; else echo "$REPO/models/probe_obb_v2.pt"; fi; }
need_weights() { [ -f "$(weights)" ] || die "no weights at $(weights) (runs in $RUNS: $(ls "$RUNS" 2>/dev/null | grep -v '\.pt$' | tr '\n' ' '))"; }
onnx()    { if [ -n "$RUN" ]; then echo "$WORK/models/${RUN}_480x640.onnx"; else echo "$REPO/models/probe_obb_v2_480x640.onnx"; fi; }
tag()     { if [ -n "$RUN" ]; then echo "$RUN"; else echo "v2"; fi; }
need_data() { [ -f "$DS/VERIFIED" ] || die "no checked dataset yet: run ./probe.sh data"; }
check_fingerprints() {   # the built dataset must match the recorded checksums of the chosen label set, file for file
  local set=$1
  (cd "$DS" && md5sum -c --quiet "$FP/${set}_train_val.md5" && md5sum -c --quiet "$FP/test.md5") >/dev/null 2>&1 \
    && [ "$(find "$DS/images" "$DS/labels" -type f ! -name '*.cache' | wc -l)" = "$(cat "$FP/${set}_train_val.md5" "$FP/test.md5" | wc -l)" ]
}

# ---------- steps ----------
step_setup() {
  command -v unzip >/dev/null && command -v curl >/dev/null || die "unzip or curl missing: run  sudo bash wsl_setup/04_host_prereqs.sh  first (docs/setup_wsl.md section 4)"
  say "Python environment ($VENV)"
  if [ -x "$VENV/bin/python" ] && "$VENV/bin/python" -c "import ultralytics, onnxruntime" 2>/dev/null; then ok "already there"
  else bash "$REPO/wsl_setup/15_yolo_env.sh"; fi
  py -c "import torch, ultralytics; print('ultralytics', ultralytics.__version__, '| torch', torch.__version__, '| GPU:', torch.cuda.is_available())"
  py -c "import torch; exit(0 if torch.cuda.is_available() else 1)" || echo "No GPU visible: data and evaluate still work, train needs an NVIDIA GPU (driver on Windows)."
  py - "$REPO/wsl_setup/requirements_yolo.txt" <<'PY' || echo "Note: not the versions v2 was trained with (above). Training works, but will not replay v2 exactly; rm -rf $VENV and run ./probe.sh setup again to get them."
import sys, importlib.metadata as md
bad = []
for line in open(sys.argv[1]):
    line = line.split('#')[0].strip()
    if not line: continue
    name, want = line.split('==')
    try: have = md.version(name).split('+')[0]
    except md.PackageNotFoundError: have = 'missing'
    if have != want: bad.append(f'{name} {have} (pinned {want})')
print('pinned versions: all match' if not bad else 'differs from the pins: ' + ', '.join(bad))
sys.exit(1 if bad else 0)
PY
  say "MATLAB (optional: only for matlab-check and ./sim.sh)"
  if [ -n "$(matlab_path)" ]; then ok "$(matlab_path)"; else echo "not found - fine for training; install it with docs/setup_wsl.md section 6 for the MATLAB steps"; fi
}

step_data() {
  mkdir -p "$WORK"
  say "Photos ($PHOTOS)"
  if [ "$(cat "$PHOTOS/UNPACKED_FROM" 2>/dev/null)" = "$PHOTOS_SHA256" ]; then ok "already unpacked"
  else
    local zip=${PHOTOS_ZIP_PATH:-}
    if [ -n "$zip" ]; then [ -f "$zip" ] || die "no file at PHOTOS_ZIP_PATH=$zip"
    else
      for c in "$WORK/$PHOTOS_ZIP" ~/Downloads/$PHOTOS_ZIP /mnt/c/Users/*/Downloads/$PHOTOS_ZIP; do [ -f "$c" ] && zip=$c && break; done
    fi
    if [ -z "$zip" ]; then
      echo "downloading $PHOTOS_ZIP from $RELEASE_URL"
      if curl -fL --retry 2 -o "$WORK/$PHOTOS_ZIP.part" "https://github.com/$GH_REPO/releases/download/$PHOTOS_TAG/$PHOTOS_ZIP"; then
        mv "$WORK/$PHOTOS_ZIP.part" "$WORK/$PHOTOS_ZIP"; zip=$WORK/$PHOTOS_ZIP
      elif command -v gh >/dev/null && gh auth status >/dev/null 2>&1 \
           && gh release download "$PHOTOS_TAG" -R "$GH_REPO" -p "$PHOTOS_ZIP" -D "$WORK" --clobber; then
        zip=$WORK/$PHOTOS_ZIP     # private repo: gh uses your login
      else rm -f "$WORK/$PHOTOS_ZIP.part"; echo "download failed (no connection, or the repo is private and gh is not logged in)"; fi
    fi
    [ -n "$zip" ] || die "photos not found. Get $PHOTOS_ZIP from
     $RELEASE_URL
     save it in your Windows Downloads folder, or run
     PHOTOS_ZIP_PATH=/path/to/$PHOTOS_ZIP ./probe.sh data"
    echo "$PHOTOS_SHA256  $zip" | sha256sum -c --quiet \
      || die "$zip is not the expected file (checksum differs; incomplete download?): delete it and download it again from $RELEASE_URL"
    rm -rf "$PHOTOS"; mkdir -p "$WORK/photos"
    unzip -q -o "$zip" -d "$WORK/photos" && echo "$PHOTOS_SHA256" > "$PHOTOS/UNPACKED_FROM" \
      && ok "unpacked $(find "$PHOTOS" -name '*.jpg' | wc -l) photos"
  fi
  say "Dataset ($DS): the v2 dataset, rebuilt from the photos and the labels in data/probe_photos"
  rm -rf "$DS"
  py "$REPO/dataset_tools/build_yolo_dataset.py" "$PHOTOS/organised" "$DS" --extra-images "$PHOTOS/recovered"
  say "Checks: integrity and copies"
  py "$REPO/dataset_tools/verify_dataset.py" "$DS" "$PHOTOS/organised" "$PHOTOS/recovered" --repo "$REPO" --sheet "$WORK/dataset_check.jpg"
  py "$REPO/dataset_tools/check_duplicates.py" "$DS"
  say "Same files as the dataset detector v2 was trained on? (data/probe_photos/fingerprints)"
  check_fingerprints v2 || die "the dataset differs from the recorded v2 dataset (photos or labels changed?)"
  echo v2 > "$DS/VERIFIED"
  ok "dataset ready and identical to the v2 dataset (train, val) and the current test split; eyeball $WORK/dataset_check.jpg"
}

step_train() {
  need_data
  local set; set=$(cat "$DS/VERIFIED")
  check_fingerprints "$set" || die "the dataset in $DS changed since it was checked: run ./probe.sh data again"
  py -c "import torch; exit(0 if torch.cuda.is_available() else 1)" || die "no GPU visible to PyTorch: training needs an NVIDIA GPU (check nvidia-smi in WSL)"
  local recipe=${set}_retrain; [ "$EPOCHS/$BATCH" = 150/16 ] || recipe=${set}_e${EPOCHS}_b${BATCH}
  [ -n "$RUN" ] || RUN=${recipe}_$(date +%Y%m%d_%H%M)
  [ ! -e "$RUNS/$RUN" ] || die "run '$RUN' already exists in $RUNS: choose a new RUN name"
  mkdir -p "$RUNS"   # Ultralytics fetches the starting weights into the current folder: keep them out of the repo
  (cd "$RUNS" && py -c "from ultralytics import YOLO; YOLO('yolo26n-obb.pt')" >/dev/null)
  echo "$START_WEIGHTS_SHA256  $RUNS/yolo26n-obb.pt" | sha256sum -c --quiet \
    || die "$RUNS/yolo26n-obb.pt is not the file v2 started from (checksum differs); delete it and run again"
  say "Training $RUN: $set labels, the v2 recipe, $EPOCHS epochs, batch $BATCH (150 epochs took 56 min on an RTX 2050)"
  (cd "$RUNS" && py "$REPO/dataset_tools/train_obb.py" "$DS/data.yaml" --name "$RUN" --epochs "$EPOCHS" --batch "$BATCH" --project "$RUNS")
  { echo "label set: $set"; py -c "import sys, torch, ultralytics; print('python', sys.version.split()[0], '| torch', torch.__version__, '| CUDA', torch.version.cuda, '| ultralytics', ultralytics.__version__)"
    nvidia-smi --query-gpu=name,driver_version --format=csv,noheader 2>/dev/null || true; py -m pip freeze; } > "$RUNS/$RUN/environment.txt"
  ok "weights: $(weights)  (environment recorded in $RUNS/$RUN/environment.txt)"
  echo "Next: RUN=$RUN ./probe.sh evaluate   (scores it and compares it with v2), then RUN=$RUN ./probe.sh export"
}

eval_split() {   # eval_split <weights> <name> <split>: per-photo results in $WORK/eval/<name>_<split>
  local out=$WORK/eval/$2_$3
  py "$REPO/dataset_tools/eval_obb.py" "$1" "$DS/data.yaml" --split "$3" \
     --recovered "$REPO/data/probe_photos/recovered_manifest.csv" --out "$out"
  cat "$DS/VERIFIED" > "$out/LABEL_SET"
}

step_evaluate() {
  need_data; need_weights
  local w; w=$(weights)
  say "Validation, model $(tag)"
  eval_split "$w" "$(tag)" val
  echo "Published v2 on the same split: 133/143 markers found, 0/67 false alarms."
  if [ -n "$RUN" ]; then
    if [ "$(cat "$WORK/eval/v2_val/LABEL_SET" 2>/dev/null)" != "$(cat "$DS/VERIFIED")" ]; then
      say "Model v2 on the same validation photos (for the paired comparison)"; eval_split "$REPO/models/probe_obb_v2.pt" v2 val
    fi
    say "$RUN vs v2 on validation (paired, per photo)"; step_compare "$WORK/eval/v2_val/per_photo.csv" "$WORK/eval/$(tag)_val/per_photo.csv"
  fi
  if [ "${TEST:-0}" = 1 ]; then
    echo "$(date -Iseconds) test split scored with $(tag) ($w)" >> "$WORK/test_split_log.txt"
    if [ -n "$RUN" ]; then say "Test split, model $(tag) (score a new model on the test split once, after choosing it)"
    else say "Test split, model v2"; fi
    eval_split "$w" "$(tag)" test
  else echo "(test split not scored; TEST=1 ./probe.sh evaluate once a new model is chosen)"; fi
  ok "per-photo results and mistake sheets in $WORK/eval/"
}

step_compare() {   # ./probe.sh compare A/per_photo.csv B/per_photo.csv
  [ $# -eq 2 ] || die "usage: ./probe.sh compare $WORK/eval/v2_val/per_photo.csv $WORK/eval/<run>_val/per_photo.csv"
  [ -f "$1" ] && [ -f "$2" ] || die "file not found: $1 or $2"
  local na nb; na=$(basename "$(dirname "$1")"); nb=$(basename "$(dirname "$2")"); na=${na%_val}; na=${na%_test}; nb=${nb%_val}; nb=${nb%_test}
  py "$REPO/dataset_tools/compare_models.py" "$1" "$2" --names "$na" "$nb" --repo "$REPO"
}

step_export() {
  [ -n "$RUN" ] || { ok "model v2 is already exported: $(onnx)"; return; }
  need_weights; local w; w=$(weights)
  say "Export $RUN to ONNX at 640x480 (what MATLAB expects)"
  mkdir -p "$WORK/models"
  (cd "$WORK/models" && cp "$w" "$RUN.pt" && py -c "from ultralytics import YOLO; YOLO('$RUN.pt').export(format='onnx', opset=17, imgsz=[480,640], simplify=True)" \
     && mv "$RUN.onnx" "$(basename "$(onnx)")")
  ok "$(onnx)"
}

step_matlab_check() {
  need_data
  [ -n "$(matlab_path)" ] || die "MATLAB not found (docs/setup_wsl.md section 6, or set MATLAB=/path/to/matlab)"
  local w o c; w=$(weights); o=$(onnx); c=$WORK/check_$(tag); [ -f "$o" ] || die "no ONNX at $o: run ./probe.sh export"
  say "MATLAB vs Python, identical pixels (tests the network port)"
  rm -rf "$c"; mkdir -p "$c"
  py "$REPO/matlab/probes_v2/eval/check_yolo_onnx_ref.py" "$w" "$DS/images/val" "$c/ref_png.csv" --n 210 --same-pixels "$c/png"
  YOLO_MODEL="$o" YOLO_REF_CSV="$c/ref_png.csv" YOLO_IMG_DIR="$c/png" mlab "run('$REPO/matlab/probes_v2/eval/check_yolo_onnx.m')" | tee "$c/same_pixels.log"
  say "MATLAB vs Python, original photos (adds resize rounding, expect up to ~0.6 px)"
  py "$REPO/matlab/probes_v2/eval/check_yolo_onnx_ref.py" "$w" "$DS/images/val" "$c/ref_jpg.csv" --n 210
  YOLO_MODEL="$o" YOLO_REF_CSV="$c/ref_jpg.csv" YOLO_IMG_DIR="$DS/images/val" mlab "run('$REPO/matlab/probes_v2/eval/check_yolo_onnx.m')" | tee "$c/original.log"
}

step_reproduce() {   # check the published v2 numbers (no training needed)
  RUN=""
  step_data
  say "Model v2 on validation and test (re-checks the published numbers; v2 is frozen, so this changes no decision)"
  TEST=1 step_evaluate
  echo
  echo "Published v2: validation 133/143 markers found, 0/67 false alarms; test 123/128 found, 1/65 false alarms"
  echo "(results/detector_v2/README.md, results/detector_v2/TEST.md). Compare with the summaries above."
  if [ -n "$(matlab_path)" ]; then step_matlab_check; else echo "MATLAB not found: skipped matlab-check."; fi
}

usage() {
cat <<EOF
ERC probe detector: train and check the model (v2 is the main one). Work folder: $WORK  (KNR_WORK=... to change)

  ./probe.sh setup              Python environment (Ultralytics, CUDA PyTorch, ONNX); checks for a GPU and MATLAB
  ./probe.sh data               get the photos, rebuild the v2 dataset from the repo's labels, check it
  ./probe.sh train              train a new model with the v2 recipe (GPU, ~1 h); prints the run name
  EPOCHS=3 ./probe.sh train     quick check that training works (a few minutes)
  RUN=<name> ./probe.sh evaluate   score a trained run on validation (no RUN: model v2; TEST=1 adds the test split)
  ./probe.sh compare A.csv B.csv   paired comparison of two models' per_photo.csv (dataset_tools/compare_models.py)
  RUN=<name> ./probe.sh export     ONNX for MATLAB (640x480)
  ./probe.sh matlab-check       MATLAB detector vs Python on the same photos (needs MATLAB)
  ./probe.sh reproduce          check the published v2 results: data + evaluate (val and test) + matlab-check
  ./probe.sh all                data, train, evaluate, export (+ matlab-check if MATLAB is installed)

Gazebo sim tests (the same as ./sim.sh <step>; needs MATLAB and the sim set up, docs/setup_wsl.md):
  ./probe.sh sim check          what the sim tests need
  ./probe.sh sim offline        recorded flyover: colour vs YOLO against the Gazebo truth (no sim running)
  ./probe.sh sim start          start the sim in 4 windows, wait for "Ready for takeoff"
  ./probe.sh sim live [yolo|colour] [altitude]   fly the probe mission, then draw the proof
  ./probe.sh sim stop           stop the sim
EOF
}

case "${1:-}" in
  setup) step_setup ;;
  data) step_data ;;
  train) step_train ;;
  evaluate) step_evaluate ;;
  compare) shift; step_compare "$@" ;;
  export) step_export ;;
  matlab-check) step_matlab_check ;;
  reproduce) step_reproduce ;;
  all) step_data; step_train; step_evaluate; step_export
       if [ -n "$(matlab_path)" ]; then step_matlab_check; else echo "MATLAB not found: skipped matlab-check."; fi ;;
  sim) shift; exec "$REPO/sim.sh" "$@" ;;                           # ./probe.sh sim <step> = ./sim.sh <step>
  sim-*) step=${1#sim-}; shift; exec "$REPO/sim.sh" "$step" "$@" ;;   # older names: sim-check, sim-live, ...
  ""|help|-h|--help) usage ;;
  *) usage; die "unknown step '$1'" ;;
esac
