# probes_v2 - probe localisation relative to the ArUco marker

Drop-in successor to `detectProbes_v1.m`. Same flight pattern; the probe detector is the YOLO model v2 by default (last year's colour detector is an option),
new geometry and clustering.

## Use

```matlab
addpath(fullfile(getenv('HOME'), 'ERC2027_Probe_Detection', 'matlab', 'probes_v2'))
p = detectProbes_v2();          % sim running, handler up, QGC open
```

Per frame, offline:

```matlab
[NE, info] = locateProbesInFrame(I, K);   % NE = [North East] in metres from marker 101
probes     = clusterProbes(allNE);        % one estimate per probe
```

## Files

| File | What it does |
|---|---|
| `detectProbes_v2.m` | Live mission: offboard (checked), takeoff, scan, land, report probes + sectors |
| `locateProbesInFrame.m` | One image -> probe positions relative to the marker |
| `detectProbePixelsColour.m` | last year's colour detector, unchanged (option: `opts.detector = @detectProbePixelsColour`) |
| `detectProbePixelsYolo.m` | YOLO-OBB detector (ONNX, `models/probe_obb_v2_480x640.onnx`), same interface |
| `clusterProbes.m` | Median mean-shift; drops clusters with < 3 detections |
| `probeSector.m` | Sector name (A1...D5), unchanged from v1 |

## Results (sim, ERC_test world, 36 recorded frames + live runs)

| | v1 as written | v1 best axis flip | v2 |
|---|---|---|---|
| Median error per detection | 0.51 m | 0.10 m | **0.037 m** |
| 90th percentile | 0.78 m | 1.06 m | **0.065 m** |
| Works when the drone has yawed | no | no | **yes** |
| Probes reported (true: 3) | 6 (3 phantom) | 6 (3 phantom) | **3** |
| Correct sectors | 1 / 3 | 3 / 3 | **3 / 3** |
| Frames with marker found | 28 / 36 | 28 / 36 | **34 / 36** |

Scored by `eval/eval_flyover.m` against the probe poses read from Gazebo, on the dataset in
[`data/flyover1`](../../data/flyover1) (36 frames: 3.5 m, 5 m and 3.5 m with 45 deg yaw).
Figure, full log and MATLAB results: [`results/v1_vs_v2/`](../../results/v1_vs_v2).

Re-run the scoring (no sim needed, ~90 s) in MATLAB: `run('matlab/probes_v2/eval/eval_flyover.m')`
(`./sim.sh offline` scores the colour detector against YOLO on the same frames). Record a new flyover with the sim running:
`run('matlab/probes_v2/eval/record_flyover.m')`, then set `KNR_FLYOVER=data/flyover_<date_time>` before scoring.

![v1 vs v2](../../results/v1_vs_v2/eval_flyover.png)

## What changed and why

1. **Marker yaw is used.** v1 assumed the image axes line up with North/East. In the sim
   the drone starts at heading ~96 deg, so v1's axes were wrong (2 of 3 sectors wrong),
   and any yaw during the mission sends every detection somewhere else (phantoms).
2. **Marker tilt is ignored.** A 15 cm marker at 3-5 m spans ~40 px, so its estimated
   tilt is noise (up to 47 deg while the IMU said < 0.3 deg). Using the full pose gave
   errors up to 0.5 m. v2 takes height + yaw from the marker and assumes a level camera
   (`geometry="pose"` keeps the full-pose version for comparison).
3. **Camera matrix from `camera_info`**, not hard-coded.
4. **Marker search at full resolution, half resolution as fallback** (34/36 vs 28/36 frames).
5. **Clustering** that doesn't split one probe into two and drops one-off detections.
6. **Offboard checked before arming** (`DroneControllerMATLAB.set_mode` can fail silently).

## Known limits / next steps

- Level-camera assumption: fine in hover (sim tilt < 0.3 deg). On the real drone in wind,
  use IMU roll/pitch plus the camera mounting angle instead of assuming level.
- Every frame needs marker 101 in view. For a wider search, chain positions through the
  drone's odometry once the marker is out of frame.
- Sim camera is 1920x1080, 90 deg HFOV. The real Camera Module 3 Wide (2304x1296, ~102 deg)
  has strong lens distortion: calibrate it and undistort pixels before `locateProbesInFrame`.
- The colour detector is the weak link for real images, so the mission uses the YOLO-OBB detector by default (see below).
- Gazebo leaks ~65 MB/min in WSL: restart the sim every ~45 min.

## YOLO-OBB detector (Dec 2026)

`detectProbePixelsYolo` runs the probe detector trained on real drone-stream photos (detector v2,
[`results/detector_v2`](../../results/detector_v2)). Same interface as the colour detector:

```matlab
[NE, info] = locateProbesInFrame(I, K, struct('detector', @detectProbePixelsYolo));
[centers, corners, scores] = detectProbePixelsYolo(I);   % pixel centres, rotated boxes, confidence
```

Needs the "Deep Learning Toolbox Converter for ONNX Model Format" add-on. The model is
`models/probe_obb_v2_480x640.onnx`, exported at 640x480: the input Ultralytics uses for the 4:3 drone-stream photos,
so MATLAB runs the model as it was scored. (The earlier 640x640 export, used before 6 Dec 2026, added grey
bands and changed results on a few hard photos.) By default the image is resized to 507 px wide first, with
antialiasing, to match the sharpness of the training photos (the marker's size in the network input is the same
either way, 640/(image width)).

Checked against Ultralytics (6 Dec 2026):
- **Network port**, `eval/check_yolo_onnx.m` with identical pixels on both sides, 210 validation photos: same photos
  detected, centres within 0.006 px, confidence within 0.0014.
- **Whole pipeline on the unresized 507x380 JPEGs** (original and recovered photos): same 133 photos detected, centre
  difference median 0.09 px, max 0.62 px (2 photos above 0.5 px), confidence up to 0.051. (The check script's own
  tolerance is 0.05, so its log `eval/logs/check_original_jpgs_6dec.log` ends with "MISMATCH" for that 0.0506; the
  same photos are detected, and the causes are below.) Two causes (independent
  check): MATLAB maps boxes back with one scale for both axes where Ultralytics 8.4.227 uses one per axis (y stretched
  by 0.066 %, at most 0.25 px; most of the median), and MATLAB's and OpenCV's bilinear resize round differently (the
  largest differences and all of the confidence difference). On 1920x1080 sim frames the scale effect is under 0.08 px.
- **Test split through MATLAB** (`eval/yolo_predict_folder.m`, scored by `dataset_tools/eval_obb.py`): 122/128
  markers found, 1/65 false alarms, centre error median 0.9 px, 90th percentile 3.1 px. Ultralytics on the same
  photos: 123/128, 1/65, 0.9 / 3.0 px. The one difference is a marker Ultralytics finds at confidence 0.28, just
  above the 0.25 threshold.

These ran on 507-px 4:3 photos (`eval/logs/`). Reproduce the network check with
`check_yolo_onnx_ref.py WEIGHTS IMG_DIR ref.csv --n 210 --same-pixels DIR`, then `check_yolo_onnx.m` with
`YOLO_REF_CSV=ref.csv YOLO_IMG_DIR=DIR`. Sim frames are 1920x1080 (16:9): after the 507-px resize they fill 640x361 of
the 640x480 input, with grey bands that Ultralytics (which pads only to a multiple of 32) would not add; on 16:9
crops of validation photos centres stayed within 0.18 px but confidence differed by up to 0.20 (separate check).
Export new models with `imgsz=[480,640]` (`docs/setup_wsl.md`).

**Sim (offline, separate check, 6 Dec 2026):** a Python copy of this MATLAB pipeline (matched to the MATLAB logs
above to 0.0005 px) with the deployed model, on the 36 recorded flyover frames: 98/98 sim probes found, no false
alarms, confidence 0.79-0.87; probe positions from those detections are 2-4 cm from the Gazebo truth (median per
segment 3.6 / 2.4 / 3.6 cm; colour detector 3.7 cm). On real photos the colour detector found only 36/92 probes and
fired on 12/45 empty photos (earlier check). Since 7 Dec 2026 the mission uses YOLO v2 by default.

**Flying with YOLO:** `detectProbes_v2()` (YOLO v2 is the default; `struct('detector', @detectProbePixelsColour)` for the colour detector);
`KNR_DETECTOR=yolo` for `eval/eval_flyover.m`; `eval/annotate_run.m` draws the proof for a flight's saved frames. Live
sim flights at 2.5, 3.5 and 5 m (12 distinct, time-stamped images each, after the Fast DDS buffer fix) placed all 3
probes within a few centimetres (about 2-6 cm) with no false probes (`results/sim_tests`). `detectProbes_v2` loads the detector on the ground
before arming (the first YOLO call took 70-210 s on the WSL laptop), takes fresh frames at each waypoint (at least
0.3 s of camera time apart, `minFrameGap`) and skips repeats, and reports a probe only if it was seen from at least 2
waypoints (`minWaypoints`). Not added (out of scope): automatic landing if a detector call fails.
Easiest way to run all of this: `./sim.sh offline`, `./sim.sh start`, `./sim.sh live` (in the repo root).

**Altitude limit:** the model was trained on photos from roughly 0.5-2.5 m (markers 19-48 px long at 507 px width,
5th-95th percentile). The sim probe is 14.3 px long at 507 px width from 3.5 m and 10.3 px from 5 m. On test photos
shrunk through this pipeline, markers found fell from 95 % to 89 / 76 / 70 / 41 % at 0.75 / 0.6 / 0.5 / 0.4 of their
size. The bright CGI probe is still found in the sim, so a sim flight tests integration, geometry and timing, not
detection at altitude: real frames from 3-5 m are needed before relying on it in flight.
