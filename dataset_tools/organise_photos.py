#!/usr/bin/env python3
"""Organise the raw ERC probe photo dumps into CVAT-ready session folders.

Deterministic and rule-based (no ML, nothing is labelled):
  1. read every <dump>/<clip>/<frame>_<unix_ts>.jpg
  2. group dumps into sessions by date (dumps of the same day whose times overlap are one session)
  3. parse each clip folder name: ground type, probe vs background ("brak"/"neg" = background), repeat no.
  4. thin each clip to at most 1 frame per --min-gap seconds (team rule: 1 frame per 1-2 s)
     and drop frames nearly identical to the previous kept frame
  5. assign whole locations (marker clips + the negative clips shot around the same point) to
     train/val/test inside every session, so every session (= lighting condition) is in val and test
     and no scene appears in two splits
  6. copy kept frames to <out>/<session>/<session>_<ground>_<probe|bg>_<rep>_<frame>.jpg and
     write manifest.csv (every input frame, kept or dropped, with the reason) + summary.md

Usage: python3 organise_photos.py RAW_DIR OUT_DIR [--min-gap 1.0] [--seed 0]
RAW_DIR holds one folder per dump (e.g. "30.11 15.00-16.00", "knr_zdjecia").
"""
import argparse, collections, csv, datetime, hashlib, os, re, shutil, sys

import cv2
import numpy as np

TZ = datetime.timezone(datetime.timedelta(hours=1))      # CET (photos are from winter)
GROUND_EN = {'asfalt': 'asphalt', 'chodnik': 'pavement', 'kostka': 'cobblestone', 'liscie': 'leaves',
             'piasek': 'sand', 'trawa': 'grass', 'ziemia': 'soil', 'slupek': 'bollard', 'pasy': 'stripes',
             'niebieskie': 'blue_paint', 'przeszkoda': 'obstacle', 'mixed': 'mixed'}
NEG_WORDS = {'brak', 'neg'}


def parse_clip(name):
    """probe_sesja4_brak_asfalt_2 -> ('asfalt', 'asfalt', True, 2); probe_7 -> ('mixed', 'probe7', False, 1)."""
    toks = name.lower().split('_')
    toks = [t for t in toks if t != 'probe' and not re.fullmatch(r'sesja\d+', t)]
    neg = any(t in NEG_WORDS for t in toks)
    toks = [t for t in toks if t not in NEG_WORDS]
    rep = 1
    if toks and toks[-1].isdigit():
        rep = int(toks[-1]); toks = toks[:-1]
    if not toks:                                   # knr_zdjecia/probe_7: numbered spots, ground not named
        return 'mixed', f'spot{rep}', neg, 1
    raw = '_'.join(toks)
    ground = re.sub(r'\d+$', '', toks[0])          # trawa2 -> trawa (second grass spot)
    loc = raw if raw != ground else ground
    return ground, loc, neg, rep


def lighting(hour, brightness):
    if brightness < 40:
        return 'dusk'
    return 'morning' if hour < 12 else ('midday' if hour < 14 else 'afternoon')


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument('raw'); ap.add_argument('out')
    ap.add_argument('--min-gap', type=float, default=1.0, help='min seconds between kept frames of a clip')
    ap.add_argument('--dup-thresh', type=float, default=2.0, help='mean abs diff (0-255, 64x48 grey) below which a frame is a duplicate')
    ap.add_argument('--split', default='70,15,15', help='train,val,test share of images per session')
    ap.add_argument('--seed', type=int, default=0)
    ap.add_argument('--locations', default=os.path.join(os.path.dirname(os.path.abspath(__file__)), 'location_groups.csv'),
                    help='CSV (session,clip,location) grouping clips shot around the same point')
    a = ap.parse_args()

    frames = []
    for dump in sorted(os.listdir(a.raw)):
        dpath = os.path.join(a.raw, dump)
        if not os.path.isdir(dpath):
            continue
        for clip in sorted(os.listdir(dpath)):
            cpath = os.path.join(dpath, clip)
            if not os.path.isdir(cpath):
                continue
            for fn in sorted(os.listdir(cpath)):
                m = re.fullmatch(r'(\d+)_(\d+\.\d+)\.jpe?g', fn, re.I)
                if not m:
                    print('skipping', os.path.join(cpath, fn), file=sys.stderr); continue
                frames.append(dict(dump=dump, clip=clip, file=fn, src=os.path.join(cpath, fn),
                                   idx=int(m.group(1)), ts=float(m.group(2))))
    if not frames:
        sys.exit('no frames found')

    # --- sessions: dumps grouped by calendar day, numbered chronologically ---
    day_of = {}
    for f in frames:
        day_of.setdefault(f['dump'], datetime.datetime.fromtimestamp(f['ts'], TZ).date())
    days = sorted(set(day_of.values()))
    for f in frames:
        f['day'] = day_of[f['dump']]
    sessions = {}
    for i, d in enumerate(days, 1):
        fs = [f for f in frames if f['day'] == d]
        t0 = datetime.datetime.fromtimestamp(min(f['ts'] for f in fs), TZ)
        t1 = datetime.datetime.fromtimestamp(max(f['ts'] for f in fs), TZ)
        sample = fs[::max(1, len(fs) // 40)]
        bright = float(np.mean([cv2.imread(f['src'], cv2.IMREAD_GRAYSCALE).mean() for f in sample]))
        light = lighting(t0.hour, bright)
        sid = f"S{i}_{d:%Y-%m-%d}_{t0:%H%M}-{t1:%H%M}_{light}"
        sessions[d] = dict(id=sid, short=f"S{i}", light=light, bright=bright,
                           dumps=sorted({f['dump'] for f in fs}), t0=t0, t1=t1)
    overrides = {}
    if a.locations and os.path.exists(a.locations):
        with open(a.locations) as fh:
            for r in csv.DictReader(l for l in fh if not l.startswith('#')):
                overrides[(r['session'].strip(), r['clip'].strip())] = r['location'].strip()
    for f in frames:
        s = sessions[f['day']]; f['session'] = s['id']; f['short'] = s['short']; f['lighting'] = s['light']
        f['ground'], f['loc'], f['neg'], f['rep'] = parse_clip(f['clip'])
        f['location'] = overrides.get((f['short'], f['clip']), f['loc'])

    # --- thinning + near-duplicate removal per clip ---
    clips = collections.defaultdict(list)
    for f in frames:
        clips[(f['session'], f['dump'], f['clip'])].append(f)
    for v in clips.values():
        v.sort(key=lambda f: f['ts'])
        last_t, last_img = -1e9, None
        for f in v:
            g = cv2.imread(f['src'], cv2.IMREAD_GRAYSCALE)
            f['w'], f['h'], f['brightness'] = g.shape[1], g.shape[0], round(float(g.mean()), 1)
            small = cv2.resize(g, (64, 48)).astype(np.float32)
            if f['ts'] - last_t < a.min_gap - 1e-6:
                f['keep'], f['reason'] = False, f'<{a.min_gap:g}s after previous kept frame'
            elif last_img is not None and float(np.abs(small - last_img).mean()) < a.dup_thresh:
                f['keep'], f['reason'] = False, 'near-identical to previous kept frame'
            else:
                f['keep'], f['reason'] = True, ''
                last_t, last_img = f['ts'], small

    # --- location-level split inside each session ---
    # A location = the marker clip(s) plus the negative clip(s) shot around the same point (same session,
    # same ground/location name, any repeat number). Its clips always go to the same split, so a scene seen
    # in training (with or without the marker) never appears in val/test.
    shares = [float(x) for x in a.split.split(',')]; shares = [x / sum(shares) for x in shares]
    names = ['train', 'val', 'test']
    locs = collections.defaultdict(list)
    for k, v in clips.items():
        locs[(k[0], v[0]['location'])].append(k)
    for sid in [s['id'] for s in sessions.values()]:
        groups = []
        for (ls, loc), ks in locs.items():
            if ls != sid:
                continue
            npos = sum(f['keep'] for k in ks for f in clips[k] if not f['neg'])
            nneg = sum(f['keep'] for k in ks for f in clips[k] if f['neg'])
            if npos + nneg:
                groups.append(dict(loc=loc, ks=ks, n=npos + nneg, pos=npos, neg=nneg))
        groups.sort(key=lambda g: hashlib.md5(f"{a.seed}{sid}{g['loc']}".encode()).hexdigest())  # deterministic shuffle
        total = sum(g['n'] for g in groups); got = dict.fromkeys(names, 0); assign = {}
        # val and test first get one location that has both marker and negative clips (if there are enough)
        paired = [g for g in groups if g['pos'] and g['neg']]
        for name in ('val', 'test'):
            if len(paired) >= 3:
                g = paired.pop(); groups.remove(g); assign[g['loc']] = name; got[name] += g['n']
        for g in sorted(groups, key=lambda g: -g['n']):
            name = max(names, key=lambda s: shares[names.index(s)] * total - got[s])
            assign[g['loc']] = name; got[name] += g['n']
        for (ls, loc), ks in locs.items():
            if ls == sid and loc in assign:
                for k in ks:
                    for f in clips[k]: f['split'] = assign[loc]

    # --- write output ---
    os.makedirs(a.out, exist_ok=True)
    for f in frames:
        tag = 'bg' if f['neg'] else 'probe'
        f['new_name'] = f"{f['short']}_{f['loc']}_{tag}_{f['rep']}_{f['idx']:06d}.jpg" if f['keep'] else ''
        if f['keep']:
            d = os.path.join(a.out, f['session']); os.makedirs(d, exist_ok=True)
            shutil.copy2(f['src'], os.path.join(d, f['new_name']))
    cols = ['session', 'lighting', 'split', 'location', 'new_name', 'keep', 'reason', 'ground', 'ground_en', 'loc',
            'probe_in_clip', 'rep', 'dump', 'clip', 'file', 'idx', 'unix_ts', 'local_time', 'w', 'h', 'brightness']
    with open(os.path.join(a.out, 'manifest.csv'), 'w', newline='') as fh:
        w = csv.DictWriter(fh, fieldnames=cols); w.writeheader()
        for f in sorted(frames, key=lambda f: (f['session'], f['clip'], f['ts'])):
            w.writerow(dict(session=f['session'], lighting=f['lighting'], split=f.get('split', ''), location=f['location'],
                            new_name=f['new_name'], keep=int(f['keep']), reason=f['reason'], ground=f['ground'],
                            ground_en=GROUND_EN.get(f['ground'], f['ground']), loc=f['loc'],
                            probe_in_clip=int(not f['neg']), rep=f['rep'], dump=f['dump'], clip=f['clip'],
                            file=f['file'], idx=f['idx'], unix_ts=f"{f['ts']:.3f}",
                            local_time=datetime.datetime.fromtimestamp(f['ts'], TZ).strftime('%Y-%m-%d %H:%M:%S'),
                            w=f['w'], h=f['h'], brightness=f['brightness']))

    # --- summary ---
    kept = [f for f in frames if f['keep']]
    L = [f"# Probe photos: organised dataset\n",
         f"Generated by `dataset_tools/organise_photos.py` (min gap {a.min_gap:g} s, duplicate threshold {a.dup_thresh:g}, "
         f"split {a.split} by location within each session, seed {a.seed}).\n",
         f"Input: {len(frames)} frames in {len(clips)} clips. Kept: **{len(kept)}** "
         f"({sum(not f['neg'] for f in kept)} from probe clips, {sum(f['neg'] for f in kept)} background, "
         f"{100 * sum(f['neg'] for f in kept) / len(kept):.0f}% background). Image size(s): "
         f"{', '.join(sorted({f'{f['w']}x{f['h']}' for f in frames}))}.\n",
         "| Session | Source folders | Lighting | Mean brightness | Clips | Kept (probe / bg) | train / val / test |",
         "|---|---|---|---|---|---|---|"]
    for s in sessions.values():
        fs = [f for f in kept if f['session'] == s['id']]
        nclips = len({k for k in clips if k[0] == s['id']})
        sp = collections.Counter(f['split'] for f in fs)
        L.append(f"| {s['id']} | {', '.join(s['dumps'])} | {s['light']} | {s['bright']:.0f} | {nclips} | "
                 f"{sum(not f['neg'] for f in fs)} / {sum(f['neg'] for f in fs)} | {sp['train']} / {sp['val']} / {sp['test']} |")
    L += ["", "| Ground | Probe clips | Background clips | Kept images |", "|---|---|---|---|"]
    for g in sorted({f['ground'] for f in frames}):
        ks = [k for k, v in clips.items() if v[0]['ground'] == g]
        L.append(f"| {g} ({GROUND_EN.get(g, g)}) | {sum(not clips[k][0]['neg'] for k in ks)} | "
                 f"{sum(clips[k][0]['neg'] for k in ks)} | {sum(f['keep'] for k in ks for f in clips[k])} |")
    drop = collections.Counter(f['reason'] for f in frames if not f['keep'])
    L += ["", "Dropped frames: " + ", ".join(f"{n} ({r})" for r, n in drop.items()) + ".", "",
          "`probe_in_clip` comes from the folder name (`brak`/`neg` = background clip). A frame from a probe clip "
          "can still show no probe (probe out of frame or not findable): leave it unlabelled in CVAT and add it to `exclude_from_training.csv`. Only `brak`/`neg` clips are negatives."]
    open(os.path.join(a.out, 'summary.md'), 'w').write('\n'.join(L) + '\n')
    print('\n'.join(L))


if __name__ == '__main__':
    main()
