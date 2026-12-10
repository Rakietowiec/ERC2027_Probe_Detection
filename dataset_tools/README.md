# dataset_tools/

The easiest way to run these is `../probe.sh` (guide: `../README.md`). Details of each tool below.

## organise_photos.py
Turns the raw photo dumps from the drone camera stream into CVAT-ready session folders.
Rule-based and deterministic: nothing is labelled, every decision is in `manifest.csv`.

```
python3 dataset_tools/organise_photos.py RAW_DIR OUT_DIR          # defaults: 1 frame/s max, 70/15/15 split
```

`RAW_DIR` holds one folder per dump (e.g. `30.11 15.00-16.00`, `knr_zdjecia`), each with one folder per
clip (`probe_<ground>_<n>` = marker clip, `..._brak_...` / `..._neg_...` = negatives around the same point),
each with `<frame>_<unix_timestamp>.jpg` files.

What it does: groups dumps into sessions by day (S1..S4, named by date, time and lighting) ->
thins every clip to at most 1 frame per second and drops near-identical frames -> groups each marker
clip with the negatives shot around the same point into a *location* -> assigns whole locations to
train/val/test inside each session (every lighting condition ends up in every split, no location name in two
splits; exception since 6 Dec 2026: the test split has no S1 photos, because S1's only test location was
removed, see `results/detector_v2/TEST.md`). Location names do not guarantee separate places: clips were filmed a minute apart while walking
between spots, and two pairs turned out to share a place (S2 `slupek` test = S2 `chodnik` train; S3 `kostka` val =
S3 `trawa` train, with S3 `chodnik` test adjoining `kostka`; see `data/probe_photos/summary.md`). For new data,
merge neighbouring clips into one location in `location_groups.csv` -> writes `OUT_DIR/<session>/<S#>_<location>_<probe|bg>_<rep>_<frame>.jpg` (e.g.
`S1_spot10_probe_1_000000.jpg`), `manifest.csv` and `summary.md`.

## How the labels were made
The boxes were drafted first and then checked by hand in CVAT: every box was reviewed and corrected or added
where needed before it went into the dataset (adjustment counts per session in `data/probe_photos/summary.md`).
The recovered frames were drafted by detector v1, then reviewed the same way. The one-off drafting and recovery tools
are not included here.

For new photos: draft boxes with the current model (`draft_with_model.py`, below), import them into CVAT, and check
every box there.

Note: CVAT may hold rod-only versions of 105 S4 grass/dirt boxes (tried for a later model and not kept); the repo's
`labels/` hold the versions v2 was trained on, so re-exporting S4 from CVAT could change them.

## location_groups.csv
Which clips belong to the same location where the folder name alone doesn't say. Decided on 5 Dec 2026
from clip timing (each marker clip is followed within ~6-30 s by its negatives) and by comparing images:

- S1: spots 9 and 10 are the same street, and `probe_brak_1` (shot 33 s after spot 10) shows it -> one location.
- S4: `asfalt_1` (skip + drain) and `asfalt_2` (tree shadows + fence) are different spots, each with its own negatives.
- S4: `slupek_2` is the white parking stripes next to the blue parking bay, which `niebieskie_brak_1` also shows
  -> `slupek_2` + `niebieskie_1` + both `niebieskie_brak` clips = "parking"; `slupek_1` + `brak_slupek_1` = the bollards on grass.

Edit the file and re-run to change a grouping; filenames do not depend on it, only the split does.

## Data notes (first dataset, 27 Nov - 2 Dec 2026)
- Frames grabbed from the drone camera stream: 507x380 px, not the 2304x1296 still-capture mode.
- Drone carried by hand 0.5-2.5 m above ground, not at mission altitude (marker looks larger than in flight).
- S2 (30 Nov, 15:13-15:29) is very dark (mean brightness 16/255) but the marker is visible when brightened:
  use CVAT's brightness/contrast sliders while labelling.

Result: [`data/probe_photos/summary.md`](../data/probe_photos/summary.md), per-frame record in `manifest.csv`.

## Checks (run on the built dataset before trusting any score)
- `verify_dataset.py DS IMAGES_ROOT EXTRA_ROOT --sheet x.jpg` - every original frame accounted for; each
  image byte-identical to its source and each label identical to the repo; splits match the manifest; no
  location in two splits; exclusions absent; negatives empty; one valid box per marker photo; a sheet of
  random photos with boxes drawn to eyeball pairing.
- `check_duplicates.py DS` - byte-identical files, and near-identical photos across splits (brightness- and
  contrast-normalised correlation, so dark dusk frames are not all called identical).
Result on ds_v2 (5 Dec 2026): 0 problems, 0 copies, 0 near-copies across splits (closest pair corr 0.87), CVAT and
repo matched on all 8 tasks. The near-copy check does **not** show that places are separate: neighbouring frames of one
clip correlate only about 0.6, below its 0.9 threshold, and it missed the two shared places above (found later by
feature matching). `verify_dataset.py`'s location check compares manifest names only.

## Detector pipeline (build, train, score, draft)
- `build_yolo_dataset.py IMAGES_ROOT OUT_DIR [--extra-images EXTRA_ROOT]` - Ultralytics dataset from the repo labels.
  Splits come from `manifest.csv` / `recovered_manifest.csv` (by location), photos in
  `exclude_from_training.csv` are left out, empty labels from no-marker clips are negatives.
- `train_obb.py DATA_YAML --name RUN` - YOLO26n-OBB from the general pretrained weights: 640 px, up to 150 epochs,
  patience 40, batch 16, rotation 180 deg, flips, seed 0. Output `~/yolo_runs/RUN` (use a new name each time).
- `eval_obb.py WEIGHTS DATA_YAML --split val|test [--recovered recovered_manifest.csv]` - per-photo result (hit /
  loose / miss / false alarm), IoU, centre error, and sheets of the mistakes. Predicts one photo per call.
  WEIGHTS can also be a CSV of predictions made elsewhere (e.g. MATLAB, `matlab/probes_v2/eval/yolo_predict_folder.m`).
- `compare_models.py A_per_photo.csv B_per_photo.csv --names A B` - paired comparison of two models on the same
  photos, by a rule fixed before it was used (markers found with McNemar, false alarms, centre error; see the script's header).
- `draft_with_model.py WEIGHTS IMAGE_DIR OUT_ZIP` - draft boxes from a model as a CVAT-importable zip.
