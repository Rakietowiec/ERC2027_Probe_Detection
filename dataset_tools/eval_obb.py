"""Per-photo evaluation of a probe detector against labels, plus a sheet of the mistakes.

    python3 eval_obb.py WEIGHTS DATA_YAML [--split val] [--conf 0.25] [--out eval_dir]
WEIGHTS may instead be a CSV of predictions made elsewhere (columns image, n, conf, x1..y4, e.g. from
matlab/probes_v2/eval/yolo_predict_folder.m); the photos are then scored with exactly the same code.

For every photo: the best prediction (one marker per photo), its confidence, its IoU with the label, and how many
further detections above the threshold there are (`extra`, up to 4). Outcome per photo:
  hit       marker labelled, predicted with IoU >= 0.5
  loose     marker labelled, prediction overlaps (0 < IoU < 0.5) - right place, box off
  miss      marker labelled, no prediction / no overlap
  false_pos no marker labelled (negative photo), something predicted
  ok_neg    negative photo, nothing predicted
Writes per_photo.csv, summary.txt and mistakes_*.jpg (prediction red, label green).
"""
import argparse, collections, csv, os, cv2, numpy as np

ap = argparse.ArgumentParser(); ap.add_argument('weights'); ap.add_argument('data')
ap.add_argument('--split', default='val'); ap.add_argument('--conf', type=float, default=0.25)
ap.add_argument('--out', default='eval')
ap.add_argument('--recovered', help='recovered_manifest.csv: also report original vs recovered photos separately')
a = ap.parse_args()
rec = set()
if a.recovered: rec = {r['new_name'] for r in csv.DictReader(open(a.recovered))}
os.makedirs(a.out, exist_ok=True)
D = dict(l.split(': ', 1) for l in open(a.data).read().splitlines() if ': ' in l and not l.startswith(' ')); root = D['path']
img_dir = os.path.join(root, D[a.split]); lab_dir = img_dir.replace('images', 'labels')
names = sorted(f for f in os.listdir(img_dir) if f.endswith('.jpg'))

def iou(p, q):
    p, q = p.astype(np.float32), q.astype(np.float32)
    inter, _ = cv2.intersectConvexConvex(p, q)
    u = cv2.contourArea(p) + cv2.contourArea(q) - inter
    return float(inter / u) if u > 0 else 0.0

if a.weights.endswith('.csv'):   # predictions made elsewhere (threshold and max detections applied there)
    P = {q['image']: q for q in csv.DictReader(open(a.weights))}
    def predict(path):
        q = P[os.path.basename(path)]; k = int(q['n'])
        pr = np.array([float(q[c]) for c in ('x1', 'y1', 'x2', 'y2', 'x3', 'y3', 'x4', 'y4')]).reshape(4, 2) if k else None
        return cv2.imread(path).shape[:2], pr, (float(q['conf']) if k else 0.0), k
else:
    from ultralytics import YOLO
    m = YOLO(a.weights)
    def predict(path):   # one photo per call: batched calls gave empty results after the first photo (5 Dec 2026)
        r = m.predict(path, imgsz=640, conf=a.conf, max_det=5, verbose=False)[0]
        k = len(r.obb) if r.obb is not None else 0
        return r.orig_shape, (r.obb.xyxyxyxy[0].cpu().numpy() if k else None), (float(r.obb.conf[0]) if k else 0.0), k

rows = []; mistakes = []
for n in names:
    (H, W), pr, c, k = predict(os.path.join(img_dir, n))
    t = open(os.path.join(lab_dir, n[:-4] + '.txt')).read().split()
    gt = np.array(t[1:9], float).reshape(4, 2) * [W, H] if t else None
    if gt is None: out = 'false_pos' if pr is not None else 'ok_neg'; v = ''
    elif pr is None: out = 'miss'; v = 0.0
    else:
        v = iou(gt, pr); out = 'hit' if v >= 0.5 else ('loose' if v > 0 else 'miss')
    cd = f'{np.hypot(*(gt.mean(0) - pr.mean(0))):.1f}' if gt is not None and pr is not None else ''
    extra = max(k - 1, 0)   # further detections above conf (deployment keeps up to 5)
    rows.append(dict(image=n, outcome=out, conf=f'{c:.3f}', iou='' if v == '' else f'{v:.2f}', centre_px=cd, extra=extra))
    if out in ('loose', 'miss', 'false_pos'):
        im = cv2.imread(os.path.join(img_dir, n))
        if gt is not None: cv2.polylines(im, [gt.astype(int)], True, (0, 255, 0), 2)
        if pr is not None: cv2.polylines(im, [pr.astype(int)], True, (0, 0, 255), 2)
        cv2.putText(im, f'{out} c={c:.2f} iou={v if v == "" else round(v, 2)}', (4, 18), 0, .55, (255, 255, 255), 2)
        cv2.putText(im, n[:-4], (4, 370), 0, .45, (255, 255, 255), 1)
        mistakes.append(im)

with open(os.path.join(a.out, 'per_photo.csv'), 'w', newline='') as f:
    w = csv.DictWriter(f, fieldnames=list(rows[0])); w.writeheader(); w.writerows(rows)
cnt = collections.Counter(r['outcome'] for r in rows)
by_s = collections.defaultdict(collections.Counter)
for r in rows: by_s[r['image'][:2]][r['outcome']] += 1
ious = [float(r['iou']) for r in rows if r['outcome'] in ('hit', 'loose')]
s = [f'{a.split}: {len(rows)} photos  conf>={a.conf}', str(dict(cnt))]
s.insert(1, f'TOTAL: {cnt["hit"] + cnt["loose"]}/{cnt["hit"] + cnt["loose"] + cnt["miss"]} markers found, '
            f'{cnt["false_pos"]}/{cnt["ok_neg"] + cnt["false_pos"]} false alarms on photos with no marker')
s += [f'  {k}: {dict(v)}' for k, v in sorted(by_s.items())]
by_l = collections.defaultdict(collections.Counter)
for r in rows: by_l[r['image'].rsplit('_', 1)[0]][r['outcome']] += 1
s += [f'    {k}: {dict(v)}' for k, v in sorted(by_l.items())]
if rec:
    for grp, keep in (('original photos', lambda n: n not in rec), ('recovered photos (v1-drafted labels)', lambda n: n in rec)):
        rr = [r for r in rows if keep(r['image'])]; c = collections.Counter(r['outcome'] for r in rr)
        iu = [float(r['iou']) for r in rr if r['outcome'] in ('hit', 'loose')]
        mk = sum(c[k] for k in ('hit', 'loose', 'miss'))
        s.append(f'  {grp}: {dict(c)}  found {c["hit"] + c["loose"]}/{mk} markers' + (f', median IoU {np.median(iu):.2f}' if iu else ''))
if ious: s.append(f'IoU of found markers: median {np.median(ious):.2f}, p10 {np.percentile(ious, 10):.2f}')
cds = [float(r['centre_px']) for r in rows if r['outcome'] in ('hit', 'loose')]
if cds: s.append(f'centre error of found markers (px, photo 507x380): median {np.median(cds):.1f}, p90 {np.percentile(cds, 90):.1f}, max {max(cds):.1f}')
open(os.path.join(a.out, 'summary.txt'), 'w').write('\n'.join(s) + '\n'); print('\n'.join(s))
for k in range(0, len(mistakes), 12):
    g = mistakes[k:k + 12]
    while len(g) % 3: g.append(np.zeros_like(g[0]))
    cv2.imwrite(os.path.join(a.out, f'mistakes_{k // 12}.jpg'), np.vstack([np.hstack(g[j:j + 3]) for j in range(0, len(g), 3)]))
print('mistake sheets:', (len(mistakes) + 11) // 12)
