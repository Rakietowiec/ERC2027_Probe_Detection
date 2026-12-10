"""Build an Ultralytics YOLO-OBB dataset from the labelled probe photos.

    python3 build_yolo_dataset.py IMAGES_ROOT OUT_DIR [--labels data/probe_photos/labels]
                                  [--manifest data/probe_photos/manifest.csv]
                                  [--exclude data/probe_photos/exclude_from_training.csv]

IMAGES_ROOT holds one folder per session (as unzipped from the session zips).
Splits come from the manifest (location-level, decided when the photos were organised), so no
location appears in two splits. Photos listed in the exclude file are left out entirely:
marker-clip photos with no visible marker must not be taught as "no marker".
With --extra-images, the recovered frames (dropped by the 1-frame-per-second rule, labelled later) are
added to the same split as their location.
--override-labels DIR swaps in an alternative label set (files of the same name).
Writes OUT_DIR/images/{train,val,test}, OUT_DIR/labels/{train,val,test}, data.yaml, counts.csv.
"""
import argparse, collections, csv, os, shutil

ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
here = os.path.dirname(os.path.abspath(__file__))
repo = os.path.dirname(here)
ap.add_argument('images_root'); ap.add_argument('out_dir')
ap.add_argument('--labels', default=os.path.join(repo, 'data/probe_photos/labels'))
ap.add_argument('--manifest', default=os.path.join(repo, 'data/probe_photos/manifest.csv'))
ap.add_argument('--exclude', default=os.path.join(repo, 'data/probe_photos/exclude_from_training.csv'))
ap.add_argument('--extra-images', help='folder holding <session>_extra folders of recovered photos (optional)')
ap.add_argument('--extra-labels', default=os.path.join(repo, 'data/probe_photos/labels_extra'))
ap.add_argument('--extra-manifest', default=os.path.join(repo, 'data/probe_photos/recovered_manifest.csv'))
ap.add_argument('--override-labels', help='folder with labels/ and labels_extra/ subfolders whose files replace the '
                'default labels of the same name')
a = ap.parse_args()

excluded = {r['file'] for r in csv.DictReader(open(a.exclude))}
rows = [dict(r, img_dir=os.path.join(a.images_root, r['session']), lab_dir=os.path.join(a.labels, r['session']))
        for r in csv.DictReader(open(a.manifest)) if r['keep'] == '1']
if a.extra_images:   # recovered frames: same session/split/location as the clip they came from
    rows += [dict(r, img_dir=os.path.join(a.extra_images, r['session'] + '_extra'),
                  lab_dir=os.path.join(a.extra_labels, r['session'] + '_extra'), extra=True)
             for r in csv.DictReader(open(a.extra_manifest))]
for sp in ('train', 'val', 'test'):
    for kind in ('images', 'labels'):
        d = os.path.join(a.out_dir, kind, sp)
        shutil.rmtree(d, ignore_errors=True); os.makedirs(d)

counts = collections.Counter(); missing = []
for r in rows:
    name = r['new_name']
    if name in excluded:
        counts[(r['split'], r['session'][:2], 'excluded')] += 1; continue
    img = os.path.join(r['img_dir'], name)
    lab = os.path.join(r['lab_dir'], name[:-4] + '.txt')
    if a.override_labels:
        ov = os.path.join(a.override_labels, 'labels_extra' if r.get('extra') else 'labels',
                          os.path.basename(r['lab_dir']), name[:-4] + '.txt')
        if os.path.exists(ov): lab = ov; counts[('override',)] += 1
    if not (os.path.exists(img) and os.path.exists(lab)):
        missing.append(name); continue
    shutil.copy2(img, os.path.join(a.out_dir, 'images', r['split'], name))
    shutil.copy2(lab, os.path.join(a.out_dir, 'labels', r['split'], name[:-4] + '.txt'))
    kind = 'marker' if open(lab).read().strip() else 'negative'
    counts[(r['split'], r['session'][:2], kind)] += 1

open(os.path.join(a.out_dir, 'data.yaml'), 'w').write(
    f"path: {os.path.abspath(a.out_dir)}\ntrain: images/train\nval: images/val\ntest: images/test\nnames:\n  0: probe\n")
with open(os.path.join(a.out_dir, 'counts.csv'), 'w') as f:
    f.write('split,session,kind,n\n')
    for key, n in sorted(counts.items()):
        if len(key) == 3: f.write(f'{key[0]},{key[1]},{key[2]},{n}\n')
for sp in ('train', 'val', 'test'):
    m = sum(n for key, n in counts.items() if len(key) == 3 and key[0] == sp and key[2] == 'marker')
    ng = sum(n for key, n in counts.items() if len(key) == 3 and key[0] == sp and key[2] == 'negative')
    print(f'{sp:5s}: {m} marker, {ng} negative')
print('excluded:', sum(n for k, n in counts.items() if len(k) == 3 and k[2] == 'excluded'), '| missing files:', len(missing),
      '| labels overridden:', counts[('override',)])
if missing: print('  e.g.', missing[:5])
