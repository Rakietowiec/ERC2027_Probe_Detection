"""Compare two detectors on the same split, by a rule fixed before it was first used (Dec 2026).

    python3 compare_models.py A_per_photo.csv B_per_photo.csv --names A B [--repo REPO]

Inputs are eval_obb.py per_photo.csv files for the same photos. Prints:
1. markers found, paired: b = found only by B, c = found only by A, overall and per location, with the exact
   one-sided McNemar p-values (B better: b > c; B worse: c > b)
2. false alarms on no-marker photos (a difference of 2 or less = no difference) and extra detections on marker photos
3. centre error on the ORIGINAL photos found by BOTH models: 90th percentile of each on that set, paired median
   difference (worse = 90th percentile worse by more than 0.5 px)
4. the verdict for B against A: worse on a criterion -> keep A; better and not worse -> B; better on one and worse on another -> no automatic answer; otherwise a tie
"""
import argparse, collections, csv, os
from math import comb
import numpy as np

ap = argparse.ArgumentParser(); ap.add_argument('a'); ap.add_argument('b'); ap.add_argument('--names', nargs=2, default=['A', 'B'])
ap.add_argument('--repo', default=os.path.dirname(os.path.dirname(os.path.abspath(__file__)))); x = ap.parse_args()
P = lambda f: os.path.join(x.repo, 'data/probe_photos', f)
loc = {r['new_name']: r['session'][:2] + ' ' + r['location'] for r in csv.DictReader(open(P('manifest.csv'))) if r['keep'] == '1'}
rec = {r['new_name'] for r in csv.DictReader(open(P('recovered_manifest.csv')))}
for r in csv.DictReader(open(P('recovered_manifest.csv'))): loc[r['new_name']] = r['session'][:2] + ' ' + r['location']
A = {r['image']: r for r in csv.DictReader(open(x.a))}; B = {r['image']: r for r in csv.DictReader(open(x.b))}
if set(A) != set(B):
    raise SystemExit(f'STOP: the two files are not for the same photos ({len(A)} vs {len(B)}); compare the same split')
na, nb = x.names
cols = lambda R: set(next(iter(R.values())).keys()) if R else set()
has_extra = 'extra' in cols(A) and 'extra' in cols(B)
has_centre = 'centre_px' in cols(A) and 'centre_px' in cols(B)
if not (has_extra and has_centre):
    print('Note: one of the files was written by an older eval_obb.py (no ' + ' / '.join(
        c for c, h in (('extra', has_extra), ('centre_px', has_centre)) if not h) + ' column); those parts are skipped.')
found = lambda r: r['outcome'] in ('hit', 'loose')

def mcnemar_one_sided(k, n):          # P(X >= k), X ~ Bin(n, 0.5)
    return sum(comb(n, i) for i in range(k, n + 1)) / 2 ** n if n else 1.0

marker = [n for n in A if A[n]['outcome'] in ('hit', 'loose', 'miss')]
neg = [n for n in A if n not in marker]
b = [n for n in marker if found(B[n]) and not found(A[n])]; c = [n for n in marker if found(A[n]) and not found(B[n])]
p_better, p_worse = mcnemar_one_sided(len(b), len(b) + len(c)), mcnemar_one_sided(len(c), len(b) + len(c))
print(f'1. markers found ({len(marker)} marker photos): {na} {sum(found(A[n]) for n in marker)}, {nb} {sum(found(B[n]) for n in marker)}')
print(f'   found only by {nb}: {len(b)}, only by {na}: {len(c)}; one-sided McNemar p({nb} better) = {p_better:.3f}, p({nb} worse) = {p_worse:.3f}')
per = collections.defaultdict(lambda: [0, 0, 0, 0])
for n in marker:
    v = per[loc[n]]; v[0] += found(A[n]); v[1] += found(B[n]); v[2] += 1; v[3] += n in rec
for k, v in sorted(per.items()): print(f'   {k:16s} {na} {v[0]:3d} / {v[2]}   {nb} {v[1]:3d} / {v[2]}   (recovered photos: {v[3]})')
s1 = 'better' if p_better < 0.05 else ('worse' if p_worse < 0.05 else 'no meaningful difference')

fa, fb = sum(A[n]['outcome'] == 'false_pos' for n in neg), sum(B[n]['outcome'] == 'false_pos' for n in neg)
ea, eb = (sum(int(R[n].get('extra') or 0) for n in marker) for R in (A, B))
xa, xb = (sum(int(R[n].get('extra') or 0) for n in neg) for R in (A, B))
s2 = 'worse' if fb - fa > 2 else ('better' if fa - fb > 2 else 'no meaningful difference')
print(f'2. false alarms on {len(neg)} no-marker photos: {na} {fa}, {nb} {fb} -> {s2}')
if has_extra: print(f'   extra detections above threshold: on marker photos {na} {ea}, {nb} {eb}; further ones on no-marker photos {na} {xa}, {nb} {xb}')

if has_centre:
  both = [n for n in marker if found(A[n]) and found(B[n]) and n not in rec and A[n]['centre_px'] and B[n]['centre_px']]
  ca = np.array([float(A[n]['centre_px']) for n in both]); cb = np.array([float(B[n]['centre_px']) for n in both])
  pa, pb = np.percentile(ca, 90), np.percentile(cb, 90)
  s3 = 'worse' if pb - pa > 0.5 else ('better' if pa - pb > 0.5 else 'no meaningful difference')
  print(f'3. centre error, {len(both)} original photos found by both: 90th pct {na} {pa:.2f} px, {nb} {pb:.2f} px; '
        f'median {na} {np.median(ca):.2f}, {nb} {np.median(cb):.2f}; paired median difference ({nb}-{na}) {np.median(cb - ca):+.2f} px -> {s3}')
else:
  s3 = 'not measured'; print('3. centre error: not in these files (skipped)')

crit = [s1, s2, s3]
if 'worse' in crit and 'better' in crit: verdict = f'mixed: {nb} better on one criterion and worse on another -> no automatic answer: weigh the criteria with the team'
elif 'worse' in crit: verdict = f'{nb} meaningfully worse -> keep {na}'
elif 'better' in crit: verdict = f'{nb} meaningfully better -> {nb}'
else: verdict = (f'tie on {"all three" if s3 != "not measured" else "the measured criteria"}: no evidence that either model is better (for a plain retrain, a tie means it reproduces {na})')
print(f'4. verdict for {nb} vs {na}: found {s1}; false alarms {s2}; centre error {s3} => {verdict}')
