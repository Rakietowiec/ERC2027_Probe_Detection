# Blind tests (9 Dec 2026)

Two tests, both blind: each method produced its answers without access to the true positions, the answers were
locked with sha256 checksums, and only then were they scored with a scorer fixed in advance. Both compare
**last year's code against ours**.

## How to read this folder

**Results:** `photos/score.txt` and `sim/score.txt` (summarised in the tables below).

**Photo test (`photos/`)**
- `truth.csv`: the answers. The test photos were renamed `IMG_001.jpg` ... `IMG_193.jpg` and shuffled so the test was
  blind; this file maps each one back to its original name and hand-drawn box (`n_boxes` 0 = empty photo).
- `predictions/predictions_<detector>.csv`: what each detector reported, one row per detection (`cx, cy` = centre in
  pixels; corners only for YOLO; `cx_matlab, cy_matlab` = MATLAB's raw values before the 0.5 px shift).
- `predictions/predictions.sha256`: the lock, made when the answers were locked. It also lists files from extra runs
  that are not part of this comparison and not included here, so check it with
  `sha256sum -c --ignore-missing predictions.sha256` (run inside `predictions/`).
- `scorer.py`: the scoring rule; `run/`: the MATLAB scripts that produced the predictions.

**Simulation test (`sim/`)**
- `truth/L1` ... `L3`: where the probes really were. `gz_poses.txt` is Gazebo's own printout of the probe, marker and
  drone positions. The hidden files `.req` (the randomly drawn positions) and `.before_probe_*` (where the probes were
  before they were moved) were kept hidden during the test on purpose.
- `answers/L1` ... `L3`: `v2/` = our mission's answer (`result.csv`: N, E in metres from marker 101; `mission.log`),
  `v1/` = last year's code on the same saved frames, `answers.sha256` = the lock. As above, check it with
  `sha256sum -c --ignore-missing answers.sha256` inside `answers/L<N>/`.
- `scripts/`: `blindB_place.sh` draws and applies a hidden layout (`blindB_apply.sh` moves the probes in Gazebo),
  `blindB_fly.sh` flies it and locks the answers, `blindB_all.sh` runs all three layouts, `v1_offline.m` runs last
  year's code on saved frames, `scoreB.py` scores. Truth and answers are written to `~/knr_probe/blindB/`.
- Correction (10 Dec): the first scoring run took the median as the upper middle value, which is wrong for an even
  number of errors. `scoreB.py` now takes the usual median; this changed only last year's median (48.0 cm printed
  then, 32.9 cm correct). `sim/score.txt` is the corrected output.

## 1. Real photos: same 193 test photos (`photos/`)

The 193 test photos (128 with a probe, 65 empty; 507x380) were renamed `IMG_001..193` and shuffled. They were run
separately from the answers (`truth.csv`, which maps each `IMG_` name back to the original frame and its hand-drawn box).

| Detector | Probes found | False alarms (empty photos) | Extra boxes | Centre error median / 90 % / max |
|---|---|---|---|---|
| Last year's colour detector, as written | 64 / 128 (50.0 %) | 15 / 65 | 1138 | 1.0 / 2.3 / 8.1 px |
| Ours: YOLO v2 in MATLAB (`detectProbePixelsYolo`, conf 0.25) | 122 / 128 (95.3 %) | 1 / 65 | 0 | 0.9 / 3.1 / 12.7 px |

- **Found:** a detection centre inside the hand-drawn box grown by 5 px. **False alarm:** any detection on an empty
  photo. **Extra:** detections on probe photos that are not the probe (`scorer.py`).
- **Last year's detector:** `detectProbePixels` copied unchanged from `matlab/detectProbes_v1.m`
  (G>120, R>60, R<220, B<120, G>B+40, min area 8).
- **Coordinates:** MATLAB outputs were shifted by -0.5 px to the image frame the labels use; the raw values are kept.
- **Limits:** the test clips were never used for training, but they come from the same photo sessions, filmed by hand
  from 0.5-2.5 m. The probe is about half that size at mission altitude (see `../../README.md`).

Re-score one detector: `python3 scorer.py predictions/predictions_yolo_v2_matlab.csv truth.csv --images <folder>`
(or `predictions_v1_colour_as_written.csv`), where `<folder>` holds the 193 test photos named `IMG_001.jpg`...
(copy them from the GitHub release using the `orig_name` column of `truth.csv`).

## 2. Simulation: three hidden layouts (`sim/`)

Before each flight, `blindB_place.sh` moved the 3 probes to random positions (within 1.4 m of the marker, at least
0.6 m from it and 0.9 m apart), saved them under `truth/` and printed only a checksum. One flight per layout: our
mission (`detectProbes_v2`, 3.5 m) flew it, and last year's v1 code was applied to the frames the mission saved.
`blindB_fly.sh` locked the answers (`answers/L*/answers.sha256`) before `scoreB.py` opened the truth. A probe counts as
found within 0.5 m, matched one to one.

| Method | Found (of 9) | False probes | Median error | Worst error |
|---|---|---|---|---|
| Ours: v2 mission in MATLAB | 9 | 0 | 1.7 cm | 10.2 cm |
| Last year's v1, on the same saved frames | 4 | 5 | 32.9 cm | 48.6 cm |

- **Flights:** L1 had one waypoint flown slightly above the 3.5 +- 0.5 m window (4.04 m); L2 and L3 flew on plan.
  The saved camera frames (about 17 MB per layout) are not in the repo.
- **Limits:** 9 probes in 3 simulated layouts: a check that the whole chain works, too few for a statistic.

Re-score: `python3 scripts/scoreB.py truth answers L1 L2 L3` (inside `sim/`).
