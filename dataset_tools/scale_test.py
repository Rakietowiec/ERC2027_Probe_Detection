"""How detection falls as the probe gets smaller (a stand-in for flying higher), on the test photos.

    python3 scale_test.py WEIGHTS DATASET_DIR [--split test] [--out scale_test.txt]

Each photo (507x380) is shrunk by a factor f and reflect-padded back to 507x380, centred, so the network input keeps
its geometry but the probe is f times smaller. A marker counts as found if any detection (conf >= 0.25) has its
centre within half the label's long side (scaled) of the label centre. Photos with no marker count a false alarm if
any detection is kept. At the 3.5 m mission altitude the probe is about 0.4-0.5 of its median size in the photos.
(First run by a separate check on 6 Dec 2026 through a Python copy of the MATLAB pipeline; this version uses
Ultralytics' own prediction at the size the model is evaluated at, 640x480.)
"""
import argparse, os
import cv2, numpy as np
from ultralytics import YOLO

ap = argparse.ArgumentParser(); ap.add_argument('weights'); ap.add_argument('ds')
ap.add_argument('--split', default='test'); ap.add_argument('--out')
ap.add_argument('--factors', default='1,0.75,0.6,0.5,0.4')
a = ap.parse_args()
model = YOLO(a.weights)
img_dir = os.path.join(a.ds, 'images', a.split); lab_dir = os.path.join(a.ds, 'labels', a.split)
names = sorted(n for n in os.listdir(img_dir) if n.lower().endswith('.jpg'))
lines = [f'{a.split}: {len(names)} photos, weights {os.path.basename(a.weights)}']
for f in (float(x) for x in a.factors.split(',')):
    found = tot = fp = neg = 0; sizes = []
    for n in names:
        I = cv2.imread(os.path.join(img_dir, n)); H, W = I.shape[:2]
        if f < 1:
            w2, h2 = round(W * f), round(H * f)
            S = cv2.resize(I, (w2, h2), interpolation=cv2.INTER_AREA)
            l, t = (W - w2) // 2, (H - h2) // 2
            I = cv2.copyMakeBorder(S, t, H - h2 - t, l, W - w2 - l, cv2.BORDER_REFLECT_101)
        else:
            w2, h2, l, t = W, H, 0, 0
        r = model.predict(I, imgsz=640, conf=0.25, max_det=5, verbose=False)[0]
        c = r.obb.xywhr[:, :2].cpu().numpy() if len(r.obb) else np.zeros((0, 2))
        lab = open(os.path.join(lab_dir, n[:-4] + '.txt')).read().split()
        if lab:
            p = np.array(lab[1:9], float).reshape(4, 2) * [W, H]
            g = p.mean(0) * [w2 / W, h2 / H] + [l, t]
            L = max(np.hypot(*(p[(i + 1) % 4] - p[i])) for i in range(4)) * f
            tot += 1; sizes.append(L)
            if len(c) and np.hypot(*(c - g).T).min() < 0.5 * L: found += 1
        else:
            neg += 1; fp += int(len(c) > 0)
    lines.append(f'f={f:.2f}: probe long side median {np.median(sizes):.1f} px at 507 px width | found {found}/{tot} = '
                 f'{100 * found / tot:.0f} % | false alarms {fp}/{neg}')
    print(lines[-1], flush=True)
if a.out: open(a.out, 'w').write('\n'.join(lines) + '\n')
