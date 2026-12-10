"""Look for copies in a built dataset: byte-identical files anywhere, and near-identical photos that sit in
different splits (that would leak test/val scenes into training).

    python3 check_duplicates.py DS_DIR [--corr 0.9]

Near-identical = correlation > --corr between 64x48 greyscale thumbnails after removing each photo's own
brightness and contrast (raw pixel difference calls all near-black dusk frames "identical"). Also reports, per split pair, the
closest cross-split pair so you can see how far apart the splits really are.
"""
import argparse, collections, hashlib, os, cv2, numpy as np

ap = argparse.ArgumentParser(); ap.add_argument('ds'); ap.add_argument('--corr', type=float, default=0.9)
a = ap.parse_args()
names, thumbs, splits, hashes = [], [], [], collections.defaultdict(list)
for sp in ('train', 'val', 'test'):
    d = os.path.join(a.ds, 'images', sp)
    for n in sorted(os.listdir(d)):
        p = os.path.join(d, n); b = open(p, 'rb').read(); hashes[hashlib.md5(b).hexdigest()].append(f'{sp}/{n}')
        im = cv2.imdecode(np.frombuffer(b, np.uint8), cv2.IMREAD_GRAYSCALE)
        t = cv2.resize(im, (64, 48), interpolation=cv2.INTER_AREA).astype(np.float32).ravel()
        thumbs.append((t - t.mean()) / (t.std() + 1e-6) / np.sqrt(t.size))
        names.append(n); splits.append(sp)
T = np.stack(thumbs); S = np.array(splits)
exact = [v for v in hashes.values() if len(v) > 1]
print(f'{len(names)} photos; byte-identical groups: {len(exact)}'); [print('  ', g) for g in exact[:10]]
close = []; nearest = {}
for i in range(len(T)):
    other = np.where(S != S[i])[0]
    c = T[other] @ T[i]; j = int(np.argmax(c)); k = other[j]
    key = tuple(sorted((S[i], S[k])))
    if key not in nearest or c[j] > nearest[key][0]: nearest[key] = (float(c[j]), names[i], names[k])
    if c[j] > a.corr and i < k: close.append((round(float(c[j]), 3), f'{S[i]}/{names[i]}', f'{S[k]}/{names[k]}'))
print(f'near-identical pairs across splits (corr > {a.corr}): {len(close)}'); [print('  ', c) for c in sorted(close, reverse=True)[:15]]
for k, (cv_, x, y) in sorted(nearest.items()): print(f'closest {k[0]}<->{k[1]}: corr {cv_:.3f}  ({x} vs {y})')
# reference: how similar are consecutive frames *within* one clip?
within = [float(T[i] @ T[i + 1]) for i in range(len(T) - 1) if S[i] == S[i + 1] and names[i].rsplit('_', 1)[0] == names[i + 1].rsplit('_', 1)[0]]
print(f'for reference, neighbouring frames of the same clip: median corr {np.median(within):.3f}')
