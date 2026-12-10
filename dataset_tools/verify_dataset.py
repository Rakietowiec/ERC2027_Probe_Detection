"""Integrity check of a built YOLO-OBB dataset against the sources.

    python3 verify_dataset.py DS_DIR IMAGES_ROOT EXTRA_ROOT [--repo REPO] [--sheet check.jpg]

Checks:
  1. every photo in the original dumps is accounted for (kept, recovered, or dropped with a reason)
  2. every dataset image has exactly one label file and vice versa; names unique across splits
  3. each image is byte-identical to its source photo; each label identical to the repo label
  4. split matches the manifest; no location appears in two splits
  5. excluded photos are absent; negatives (_bg_) have empty labels; marker photos have exactly one box,
     8 coords in [0,1], non-degenerate
  6. optional: a sheet of random photos with their boxes drawn, to eyeball image<->label pairing
"""
import argparse, collections, csv, filecmp, os, random, sys

ap = argparse.ArgumentParser(); ap.add_argument('ds'); ap.add_argument('images_root'); ap.add_argument('extra_root')
ap.add_argument('--repo', default=os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
ap.add_argument('--override-labels', help='the same --override-labels folder given to build_yolo_dataset.py')
ap.add_argument('--sheet'); a = ap.parse_args()
P = lambda *x: os.path.join(a.repo, 'data/probe_photos', *x)
problems = []; bad = problems.append

man = list(csv.DictReader(open(P('manifest.csv'))))
rec = list(csv.DictReader(open(P('recovered_manifest.csv'))))
exc = {r['file'] for r in csv.DictReader(open(P('exclude_from_training.csv')))}

# 1. accounting
kept = [r for r in man if r['keep'] == '1']
rec_keys = {(r['dump'], r['clip'], r['idx']) for r in rec}
dropped = [r for r in man if r['keep'] == '0' and (r['dump'], r['clip'], r['idx']) not in rec_keys]
reasons = collections.Counter(r['reason'] for r in dropped)
print(f'1. original frames {len(man)} = kept {len(kept)} + recovered {len(rec)} + not used {len(dropped)}')
for k, v in reasons.items(): print(f'     not used: {v} x {k}')
if len(kept) + len(rec) + len(dropped) != len(man): bad('frame accounting does not add up')

# expected dataset content
exp = {}
for r in kept: exp[r['new_name']] = (r['split'], r['location'], r['session'], os.path.join(a.images_root, r['session']), P('labels', r['session']))
for r in rec: exp[r['new_name']] = (r['split'], r['location'], r['session'], os.path.join(a.extra_root, r['session'] + '_extra'), P('labels_extra', r['session'] + '_extra'))
if len(exp) != len(kept) + len(rec): bad('duplicate photo names between kept and recovered')

# 2-5
seen = {}; locs = collections.defaultdict(set); counts = collections.Counter()
for sp in ('train', 'val', 'test'):
    imgs = set(os.listdir(os.path.join(a.ds, 'images', sp))); labs = set(os.listdir(os.path.join(a.ds, 'labels', sp)))
    if {i[:-4] for i in imgs} != {l[:-4] for l in labs}: bad(f'{sp}: image/label files do not pair up')
    for n in sorted(imgs):
        if n in seen: bad(f'{n} in both {seen[n]} and {sp}')
        seen[n] = sp
        if n not in exp: bad(f'{n} not in any manifest'); continue
        split, loc, sess, src_dir, lab_dir = exp[n]
        if split != sp: bad(f'{n} in {sp}, manifest says {split}')
        if n in exc: bad(f'{n} is excluded but present')
        locs[(sess, loc)].add(sp)
        if not filecmp.cmp(os.path.join(a.ds, 'images', sp, n), os.path.join(src_dir, n), shallow=False): bad(f'{n} image differs from source')
        lab = open(os.path.join(a.ds, 'labels', sp, n[:-4] + '.txt')).read()
        src = os.path.join(lab_dir, n[:-4] + '.txt')
        if a.override_labels:
            ov = os.path.join(a.override_labels, os.path.relpath(lab_dir, P()), n[:-4] + '.txt')
            if os.path.exists(ov): src = ov
        if lab != open(src).read(): bad(f'{n} label differs from repo')
        lines = [l.split() for l in lab.splitlines() if l.strip()]
        if '_bg_' in n:
            if lines: bad(f'{n} negative with a box')
            counts[(sp, 'negative')] += 1
        else:
            if len(lines) != 1: bad(f'{n} marker photo with {len(lines)} boxes')
            for l in lines:
                v = [float(x) for x in l[1:]]
                if l[0] != '0' or len(v) != 8 or min(v) < 0 or max(v) > 1: bad(f'{n} malformed box')
                xs, ys = v[0::2], v[1::2]
                if max(xs) - min(xs) < 1e-3 and max(ys) - min(ys) < 1e-3: bad(f'{n} degenerate box')
            counts[(sp, 'marker')] += 1
missing = [n for n, e in exp.items() if n not in seen and n not in exc]
if missing: bad(f'{len(missing)} photos neither in the dataset nor excluded, e.g. {missing[:3]}')
leak = {k: v for k, v in locs.items() if len(v) > 1}
if leak: bad(f'locations in several splits: {leak}')
print('2-5. dataset:', ', '.join(f'{sp} {counts[(sp, "marker")]} marker + {counts[(sp, "negative")]} negative' for sp in ('train', 'val', 'test')))
print(f'     excluded (absent as intended): {len([n for n in exp if n in exc])};  locations: {len(locs)}, no location name in two splits (two places are shared under different names: S2 slupek test = S2 chodnik train, S3 kostka val = S3 trawa train)' if not leak else '')

if a.sheet:
    import cv2, numpy as np
    random.seed(1); pick = random.sample([n for n in seen if '_probe_' in n], 24); tiles = []
    for n in pick:
        sp = seen[n]; im = cv2.imread(os.path.join(a.ds, 'images', sp, n)); H, W = im.shape[:2]
        for l in open(os.path.join(a.ds, 'labels', sp, n[:-4] + '.txt')).read().splitlines():
            p = (np.array(l.split()[1:9], float).reshape(4, 2) * [W, H]).astype(int)
            cv2.polylines(im, [p], True, (0, 0, 255), 2); cv2.circle(im, tuple(p.mean(0).astype(int)), 22, (255, 0, 255), 2)
        im = cv2.resize(im, (338, 253)); cv2.putText(im, f'{sp} {n[:-4]}', (3, 16), 0, .42, (255, 255, 255), 1); tiles.append(im)
    cv2.imwrite(a.sheet, np.vstack([np.hstack(tiles[r * 6:r * 6 + 6]) for r in range(4)]))
print('PROBLEMS:', len(problems)); [print('  -', p) for p in problems[:30]]
sys.exit(1 if problems else 0)
