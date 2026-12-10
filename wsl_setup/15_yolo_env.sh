#!/usr/bin/env bash
# Python environment for training the YOLO-OBB probe detector on the GPU, in WSL.
# Creates ~/yolo-venv (Python 3.10 from 04_host_prereqs.sh) with Ultralytics + CUDA PyTorch + ONNX.
# Needs only the Windows NVIDIA driver; never install a Linux NVIDIA driver/CUDA toolkit in WSL.
set -e
LOGDIR=${KNR_LOG_DIR:-$HOME/knr_logs}; mkdir -p "$LOGDIR"
exec > >(tee "$LOGDIR/15_yolo_env.log") 2>&1
VENV=${YOLO_VENV:-$HOME/yolo-venv}
echo "=== $(date) YOLO env in $VENV"
nvidia-smi --query-gpu=name,memory.total,driver_version --format=csv,noheader 2>/dev/null \
  || echo "No NVIDIA GPU visible in WSL (fine for building the dataset and evaluating; training needs one)"
command -v python3.10 >/dev/null || { echo "python3.10 missing: run  sudo bash wsl_setup/04_host_prereqs.sh  first"; exit 1; }
[ -x "$VENV/bin/pip" ] || python3.10 -m venv --clear "$VENV"   # also repairs a half-made environment
"$VENV/bin/pip" install -q -U pip
# Versions used for detectors v1 and v2 (Dec 2026); newer ones probably work but may not reproduce the results exactly.
"$VENV/bin/pip" install --progress-bar off -r "$(dirname "$0")/requirements_yolo.txt"
"$VENV/bin/python" - <<'PY'
import torch, ultralytics
print("ultralytics", ultralytics.__version__, "| torch", torch.__version__, "| CUDA build", torch.version.cuda)
print("GPU available:", torch.cuda.is_available(), "|", torch.cuda.get_device_name(0) if torch.cuda.is_available() else "-")
PY
grep -q "alias knr-yolo=" ~/.bashrc || { echo "alias knr-yolo='source $VENV/bin/activate'" >> ~/.bashrc; echo "added the alias knr-yolo to ~/.bashrc"; }
echo "=== DONE OK  (activate with: knr-yolo  or  source $VENV/bin/activate)"
