#!/usr/bin/env bash
# Smoke test of the training chain: 3 GPU epochs of yolo26n-obb on Ultralytics' tiny DOTA8 sample,
# then export to ONNX (the format MATLAB imports). Takes a few minutes. Output: ~/yolo_runs/smoke
set -e
LOGDIR=${KNR_LOG_DIR:-$HOME/knr_logs}; mkdir -p "$LOGDIR"
exec > >(tee "$LOGDIR/16_yolo_test.log") 2>&1
VENV=${YOLO_VENV:-$HOME/yolo-venv}
cd "$HOME"
"$VENV/bin/python" - <<'PY'
import os, time
from ultralytics import YOLO
t = time.time()
model = YOLO("yolo26n-obb.pt")
model.train(data="dota8.yaml", epochs=3, imgsz=640, batch=4, workers=2, device=0,
            project=os.path.expanduser("~/yolo_runs"), name="smoke", exist_ok=True, plots=False)
best = os.path.expanduser("~/yolo_runs/smoke/weights/best.pt")
onnx = YOLO(best).export(format="onnx", imgsz=640, opset=17)
print("ONNX:", onnx, f"{os.path.getsize(onnx)/1e6:.1f} MB")
print(f"=== SMOKE TEST OK in {time.time()-t:.0f} s")
PY
