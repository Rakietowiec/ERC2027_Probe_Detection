"""Draft OBB boxes on unlabelled photos with a trained model, as a CVAT-importable zip.

    python3 draft_with_model.py WEIGHTS IMAGE_DIR OUT_ZIP [--conf 0.25] [--max-det 1] [--report report.csv]

IMAGE_DIR is one session folder; its name is used as the folder inside the zip, matching how the
folder was uploaded to CVAT (as the first drafts were). Keeps the single most confident box per
photo (one marker per photo in this dataset). Photos from no-marker clips (`_bg_` in the name)
get no box regardless of what the model says, but their detections are listed in the report so
false positives can be inspected.
"""
import argparse, csv, io, os, zipfile
from ultralytics import YOLO

ap = argparse.ArgumentParser(); ap.add_argument('weights'); ap.add_argument('image_dir'); ap.add_argument('out_zip')
ap.add_argument('--conf', type=float, default=0.25); ap.add_argument('--max-det', type=int, default=1)
ap.add_argument('--report'); ap.add_argument('--imgsz', type=int, default=640)
a = ap.parse_args()

folder = os.path.basename(os.path.normpath(a.image_dir))
names = sorted(f for f in os.listdir(a.image_dir) if f.lower().endswith('.jpg'))
m = YOLO(a.weights)
rows, labels = [], {}
for i in range(0, len(names), 1):   # one photo per call (see eval_obb.py note)
    batch = [os.path.join(a.image_dir, n) for n in names[i:i + 1]]
    for n, r in zip(names[i:i + 1], m.predict(batch, imgsz=a.imgsz, conf=a.conf, max_det=a.max_det, verbose=False)):
        ob = r.obb
        if ob is None or len(ob) == 0:
            rows.append(dict(image=n, conf='', boxed=0)); continue
        c = float(ob.conf[0]); pts = ob.xyxyxyxyn[0].cpu().numpy().reshape(-1)
        neg = '_bg_' in n
        if not neg:
            labels[n] = '0 ' + ' '.join(f'{v:.6f}' for v in pts.clip(0, 1)) + '\n'
        rows.append(dict(image=n, conf=f'{c:.3f}', boxed=0 if neg else 1))

with zipfile.ZipFile(a.out_zip, 'w', zipfile.ZIP_DEFLATED) as z:
    z.writestr('data.yaml', 'path: .\ntrain: train.txt\nnames:\n  0: probe\n')
    z.writestr('train.txt', ''.join(f'images/train/{folder}/{n}\n' for n in names))
    for n in names:
        z.writestr(f'labels/train/{folder}/{n[:-4]}.txt', labels.get(n, ''))
if a.report:
    with open(a.report, 'w', newline='') as f:
        w = csv.DictWriter(f, fieldnames=['image', 'conf', 'boxed']); w.writeheader(); w.writerows(rows)
mk = [r for r in rows if '_probe_' in r['image']]; bg = [r for r in rows if '_bg_' in r['image']]
print(f'{folder}: {len(names)} photos | marker photos boxed {sum(r["boxed"] for r in mk)}/{len(mk)} '
      f'| no-marker photos with a detection (not boxed) {sum(1 for r in bg if r["conf"])}/{len(bg)}')
