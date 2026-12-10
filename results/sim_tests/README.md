# Probe detector in the Gazebo sim (6-7 Dec 2026)

Model: detector v2 (`models/probe_obb_v2_480x640.onnx`) through `matlab/probes_v2`, compared with the colour detector.
World: ERC_test (PX4 SITL + Gazebo, x500 with a downward camera, 1920x1080, fx = 960).

**How errors are measured:**
- **Reported probe:** a cluster of at least 3 single-frame detections; in live flights they must also come from at least 2 waypoints.
- **Error:** the distance from each reported probe to the nearest Gazebo probe "visual centre" (model pose + R * [0, 0, -0.097] m).
- **Coordinates:** metres relative to ArUco marker 101 (x = East, y = North).

To re-run any test: `./sim.sh offline`, `./sim.sh start`, then `./sim.sh live [yolo|colour] [altitude]`.

## Background
The first live flights (6 Dec) re-used stale camera frames. That was fixed (camera transport buffers in
`wsl_setup/07_matlab_prep.sh`, fresh-frame rules in `detectProbes_v2`), and the flights were redone ("run 1"). Two
mission rules were added after a separate check of run 1 (a probe needs detections from at least 2 waypoints; frames
at one waypoint at least 0.3 s apart), and the flights were redone again ("run 2", below). The run 2 flight
folders and mission logs are in this folder; run 1's are not included.

## Results (run 2, current code)
Flight records for the live rows: `flight_yolo_2.5m/`, `flight_yolo_3.5m/`, `flight_yolo_5m/`, `flight_colour_3.5m/` (summary, detections, map, one frame per waypoint) and `mission_logs/`.

| Test | Detector | Probes reported | Error A1 / B3 / D1 (reported probe) | Frames: distinct (with marker 101) | Detections used | Single-frame error, median / max |
|---|---|---|---|---|---|---|
| Level 1: recorded flyover, offline (3.5 m, 5 m, 3.5 m turned 45 deg) | colour | 3/3, no phantoms | 3.4 / 4.7 / 0.5 cm | 31 of 36 (34) | 94 | 3.7 cm (90th pct 6.5) |
| Level 1, same frames | YOLO | 3/3, no phantoms | 3.0 / 5.3 / 0.5 cm | 31 of 36 (34) | 94 | 3.7 cm (90th pct 7.2) |
| Live flight, 3.5 m (flown 3.6-3.7 m) | colour | 3/3, correct sectors, no phantoms | 5.0 / 4.7 / 0.5 cm | 12 of 12 (9) | 24 | 4.5 / 6.2 cm |
| Live flight, 3.5 m (flown 3.4-3.6 m) | YOLO | 3/3, correct sectors, no phantoms | 3.3 / 4.9 / 1.4 cm | 12 of 12 (9) | 24 | 3.8 / 6.7 cm |
| Live flight, 5 m (flown 4.8-5.1 m) | YOLO | 3/3, correct sectors, no phantoms | 2.9 / 3.6 / 0.8 cm | 12 of 12 (12) | 33 | 3.1 / 11.3 cm |
| Live flight, 2.5 m (flown 2.4-2.6 m) | YOLO | 3/3, correct sectors, no phantoms | 3.9 / 5.3 / 3.4 cm | 12 of 12 (9) | 24 | 4.1 / 6.0 cm |

Waypoints per reported probe: A1 3, B3 3, D1 2 in the 2.5 and 3.5 m flights. At 5 m: A1 4, B3 3, D1 4.

**7 Dec 2026, run with `./sim.sh` from a fresh copy:** live YOLO 3.5 m gave 3/3, errors 1.2 / 3.0 / 4.5 cm, no phantoms.
A blind flight followed, with the probes moved to random spots kept hidden until the mission's answer was locked. It gave 3/3, errors
1.1 / 2.2 / 3.8 cm, no phantoms. Details: `2026-12-07_blind/README.md`.

Altitudes are the commanded ones. The flown heights in brackets are camera heights estimated from marker 101 in each
frame. The 2.5 m flight of run 1 came in low (1.7-2.1 m), which shrank its view; run 2 flew at the commanded height.
In run 2, D1 was therefore seen from 2 waypoints and passes the new rule.

**Run 1 vs run 2:** both runs reported 3/3 in every setting, and every per-probe error was within 1.2 cm of the
other run's. The repeat suggests the results are stable from flight to flight.

**How precise these numbers are:**
- **Ground truth:** for the three probes (N, E in metres from marker 101) it is A1 +1.342, +0.244; B3 -0.680, +0.690; D1 +0.332, -1.291.
- **Where the truth comes from:** `data/flyover1/gz_poses.txt`, dumped after an earlier flyover and not re-read after these flights. All flights land within 2-6 cm of the same points, so a moved probe is unlikely.
- **Treat errors as "about 2-6 cm", not to the millimetre:**
  - On run 1, the separate check used an equally valid marker-corner estimator and got 1.9-5.2 cm per probe.
  - With that estimator, D1 at 5 m came out at 3.4 cm, not 0.3 cm, because marker 101 is only 26-29 px across at that height.
  - Its worst single frame at 5 m was 19.3 cm, not 12.2 cm.
- **The flights are not independent samples:** the errors are mostly a fixed offset per probe that repeats in every flight and with both detectors (A1 about 3-5 cm too far north).
- **The truth point matters:** errors are measured to the probe's "visual centre". Measured to the raw Gazebo model origin, they would be 4-14 cm (run 2; 6-13 cm in run 1). The 0.097 m shift was chosen after looking at the level-1 data.

### Frame checks (run 2)
In every flight the 12 saved frames have different pixels and strictly increasing camera time stamps, frames at one
waypoint are at least 0.30 s apart, and no waypoint ran out of time waiting for an image.

### Detections per waypoint
Waypoints, east of marker 101: 0, +1.5, -1.5, 0 m. Each waypoint takes 3 frames.

| Flight | Waypoint 1 | Waypoint 2 | Waypoint 3 (west) | Waypoint 4 |
|---|---|---|---|---|
| colour 3.5 m | 3 / 9 | 3 / 6 | 0 / 3 | 3 / 9 |
| YOLO 3.5 m | 3 / 9 | 3 / 6 | 0 / 3 | 3 / 9 |
| YOLO 5 m | 3 / 9 | 3 / 9 | 3 / 6 | 3 / 9 |
| YOLO 2.5 m | 3 / 9 | 3 / 6 | 0 / 3 | 3 / 9 |

Each cell reads "frames with marker 101 / probe boxes drawn".

**Waypoint 3 (west) at 2.5-3.5 m:** the probe is boxed correctly, but these frames give no position, because positions are measured only from marker 101:
- **At 3.5 m:** marker 101 sits on the top edge of the frame (frame `waypoint3_frame2.png` of the 3.5 m YOLO flight), and MATLAB's `readArucoMarker` does not find it. In run 1 the independent check found it fully in frame there and decodable with OpenCV on an upsampled image. Padding the image before marker detection would recover these frames. That was not done.
- **At 2.5 m:** the marker is out of view.

So at 3.5 m and below, D1 rests on waypoints 1 and 4. Those two waypoints are the same spot (E = 0) on two separate hovers, so "2 waypoints" there means two hovers, not two viewpoints.

For comparison, last year's code as written (`detectProbes_v1` maths) on the level-1 frames reported 6 probes for 3, so 3 were phantoms, and its median single-frame error was 51 cm (`level1_offline/eval_colour.log`). With its best axis flip, the median fell to 10.4 cm, but the 3 phantoms remained. An independent Python recomputation with different marker-corner settings moves the errors by 1-3 cm, so a centimetre's difference between rows means nothing.

## What each folder holds
- `level1_offline/`: what `./sim.sh offline` gives: the MATLAB evaluation logs (`eval_flyover.m`, colour and YOLO) and
  their maps (left: last year's maths; right: current geometry).
- `2026-12-07_blind/`: the 7 Dec flights made with `./sim.sh`, including the blind test and the test of the flight warnings.
  Each flight has `summary.txt`, `map.png` (every detection against the Gazebo truth), `detections.csv` and the mission log.

## How to read it
- **What it shows:** in live flights at 2.5-5 m, on distinct and correctly timed images, the whole chain works with YOLO and with the colour detector:
  - camera -> detector -> marker 101 pose -> ground position -> clustering -> sectors;
  - errors of a few centimetres per reported probe (0.5-5.3 cm in run 2 and 0.3-6.2 cm in run 1 as computed here; 1.9-5.2 cm for run 1 in the independent check);
  - no false probes. With the deployed preprocessing (resize to 507 px wide, then letterbox), YOLO gave no candidate even at confidence 0.02 on the other drone model, rocks or the second ArUco marker.
  - That margin rests on the resize step. The same weights run through Ultralytics' default full-image path box marker 102 in 3 frames (confidence 0.26-0.50) and marker 101 in one (0.37).
- **What it does not show: detection on real images at altitude.**
  - The sim probe is bright CGI yellow, so the sim does not stress the detector. YOLO's confidence was 0.81-0.88 at 2.5 and 3.5 m; at 5 m its lowest was 0.52 (run 1) and 0.77 (run 2).
  - Real probes at 3.5-5 m are still unmeasured. Test photos shrunk to the 3.5 m scale suggest about 41-69 % would be found, and fewer at 5 m (`results/detector_v2/TEST.md`).
- **The two detectors tie in the sim.** At 3.5 m the two flights had similar but not identical views (flown 3.6-3.7 m and 3.4-3.6 m). They got the same detections per waypoint, and their per-probe errors differ by 0.2-1.7 cm, within the estimator noise above.
- **What the 3-detection, 2-waypoint rule protects against:**
  - A false box seen in only one hover can no longer become a reported probe.
  - A scene object that the detector boxes from every view (for example a marker, if the resize step were changed) still would.
  - At 2.5-3.5 m, D1's two waypoints are the same spot visited twice.
- **Level-camera geometry:** an earlier check measured the drone's tilt in the sim at 0-0.3 deg while taking frames (not re-measured for these flights; it cannot be measured from the frames), so the "camera looks straight down" assumption is close to exact there. On a real drone, 2-5 deg of tilt at 3.5 m moves points by roughly 12-30 cm. The sim cannot test that.
- **YOLO start-up:** the first YOLO call took 70-210 s on this laptop (run 2: 71-125 s) (loading the network in MATLAB under WSL), which is why the mission now does it on the ground.
- Two flights per setting (run 1 with the previous rules, run 2 with the current ones); both gave 3/3 every time.
