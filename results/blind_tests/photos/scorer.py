"""Blind photo test - scoring (fixed before any detector was run).

A probe photo counts as FOUND if at least one detection centre lies inside the hand-drawn rotated box
grown by MARGIN px on every side. An empty photo is a FALSE ALARM if it has any detection.
EXTRA = detections on probe photos whose centre is outside the grown box.
CENTRE ERROR = distance (px) from the closest detection centre inside the grown box to the box centre.

Usage:
  python3 scorer.py predictions.csv truth.csv            (test: truth.csv with columns blind_id, boxes)
  python3 scorer.py predictions.csv --labels DIR          (train: Ultralytics OBB label files DIR/<name>.txt)
predictions.csv columns: image, detector, cx, cy  (one row per detection; images with no detection may be absent)
Image size is read from the image files: pass --images DIR.
"""
import csv, json, math, os, sys, statistics
from collections import defaultdict
from PIL import Image

MARGIN = 5.0


def grown_contains(poly, x, y, m):
    # point inside convex polygon grown by m px: inside, or within m px of an edge
    n = len(poly); sign = 0; inside = True
    for i in range(n):
        (x1, y1), (x2, y2) = poly[i], poly[(i + 1) % n]
        c = (x2 - x1) * (y - y1) - (y2 - y1) * (x - x1)
        if c != 0:
            s = 1 if c > 0 else -1
            if sign == 0: sign = s
            elif s != sign: inside = False
    if inside: return True
    for i in range(n):
        (x1, y1), (x2, y2) = poly[i], poly[(i + 1) % n]
        dx, dy = x2 - x1, y2 - y1; L = dx * dx + dy * dy
        t = 0 if L == 0 else max(0, min(1, ((x - x1) * dx + (y - y1) * dy) / L))
        if math.hypot(x - (x1 + t * dx), y - (y1 + t * dy)) <= m: return True
    return False


def score(preds, truth, sizes):
    res = defaultdict(lambda: {"probe": 0, "found": 0, "empty": 0, "fa": 0, "extra": 0, "err": []})
    dets = defaultdict(list)
    detectors = sorted({p["detector"] for p in preds})
    for p in preds:
        dets[(p["detector"], p["image"])].append((float(p["cx"]), float(p["cy"])))
    for d in detectors:
        r = res[d]
        for img, boxes in truth.items():
            W, H = sizes[img]
            D = dets.get((d, img), [])
            if not boxes:
                r["empty"] += 1; r["fa"] += 1 if D else 0; continue
            r["probe"] += 1
            polys = [[(b[i] * W, b[i + 1] * H) for i in range(0, 8, 2)] for b in boxes]
            hit = False; best = None
            for (x, y) in D:
                inside = [p for p in polys if grown_contains(p, x, y, MARGIN)]
                if inside:
                    hit = True
                    cx = sum(q[0] for q in inside[0]) / 4; cy = sum(q[1] for q in inside[0]) / 4
                    e = math.hypot(x - cx, y - cy); best = e if best is None else min(best, e)
                else:
                    r["extra"] += 1
            if hit: r["found"] += 1; r["err"].append(best)
    return res


def main():
    a = sys.argv[1:]
    preds = list(csv.DictReader(open(a[0])))
    imgdir = a[a.index("--images") + 1]
    truth = {}
    if "--labels" in a:
        ld = a[a.index("--labels") + 1]
        for f in os.listdir(imgdir):
            p = os.path.join(ld, f.rsplit(".", 1)[0] + ".txt")
            truth[f] = [list(map(float, l.split()[1:])) for l in open(p) if l.strip()] if os.path.exists(p) else []
    else:
        for r in csv.DictReader(open(a[1])):
            truth[r["blind_id"]] = json.loads(r["boxes"])
    sizes = {f: Image.open(os.path.join(imgdir, f)).size for f in truth}
    res = score(preds, truth, sizes)
    print(f"{'detector':32s} found        false alarms   extra  centre err median/90%/max px")
    for d, r in res.items():
        e = sorted(r["err"])
        q = lambda f: e[min(len(e) - 1, int(f * len(e)))] if e else float("nan")
        print(f"{d:32s} {r['found']:3d}/{r['probe']:<3d} ({100*r['found']/max(1,r['probe']):5.1f}%)  "
              f"{r['fa']:3d}/{r['empty']:<3d}  {r['extra']:5d}   "
              f"{(statistics.median(e) if e else float('nan')):.1f} / {q(0.9):.1f} / {(max(e) if e else float('nan')):.1f}")


if __name__ == "__main__":
    main()
