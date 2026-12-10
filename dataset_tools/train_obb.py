"""Train the probe detector (Ultralytics YOLO-OBB).

    python3 train_obb.py DATA_YAML [--name v1_nano] [--model yolo26n-obb.pt] [--epochs 150] [--batch 16]

Settings, and why:
  imgsz 640      photos are 507x380; a slight upscale gives the thin rod a few more pixels
  degrees 180    camera looks down, so the marker can lie in any direction
  flipud/fliplr  same reason
  patience 40    stop once validation mAP50-95 has not improved for 40 epochs (it also picks best.pt, so check that
                 validation labels do not penalise the label style being tested)
Everything else is Ultralytics' default (colour jitter, mosaic, scale 0.5).
Only train + val are used here; score the test split only after the model is chosen, and report every look at it.
"""
import argparse, os
from ultralytics import YOLO

ap = argparse.ArgumentParser(); ap.add_argument('data')
ap.add_argument('--name', default='v1_nano'); ap.add_argument('--model', default='yolo26n-obb.pt')
ap.add_argument('--epochs', type=int, default=150); ap.add_argument('--batch', type=int, default=16)
ap.add_argument('--project', default=os.path.expanduser('~/yolo_runs'))
a = ap.parse_args()

m = YOLO(a.model)
m.train(data=a.data, epochs=a.epochs, patience=40, imgsz=640, batch=a.batch, device=0, workers=2,
        degrees=180, flipud=0.5, fliplr=0.5, project=a.project, name=a.name, exist_ok=True, seed=0,
        deterministic=False, plots=True)
best = os.path.join(a.project, a.name, 'weights', 'best.pt')
r = YOLO(best).val(data=a.data, split='val', imgsz=640, batch=a.batch, device=0, plots=False,
                  project=a.project, name=a.name + '_val', exist_ok=True)
print(f'=== VAL  mAP50={r.box.map50:.3f}  mAP50-95={r.box.map:.3f}  P={r.box.mp:.3f}  R={r.box.mr:.3f}')
print('=== TRAINING DONE', best)
