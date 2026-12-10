# ERC 2027 probe detection

Finding the ERC probes from the drone's downward camera and reporting each probe's position relative to ArUco marker 101.
A YOLO26n-OBB detector, trained on real drone-stream photos of the golden probe, finds the probe in each frame; MATLAB
mission code flies a scan in the Gazebo sim, turns the detections into positions in metres from the marker, and merges
repeated sightings. **Model v2 is the one in use** (`models/probe_obb_v2.pt`, and `models/probe_obb_v2_480x640.onnx`
for MATLAB; the mission `matlab/probes_v2/detectProbes_v2.m` uses it by default).

Recruitment project of the KNR drone section (ERC 2027): Piotr Glos, Karol Nierubca, Patrick Wanat; supervisor Konrad Tokarek.

## Results in one paragraph
On the test split (5 clips filmed from about 0.5-2.5 m), v2 found 123 of 128 labelled probe frames and raised 1
false alarm in 65 frames with no probe; through MATLAB it found 122, with the centre within 5 px in 115. "Found"
means the box overlaps the label at all (with IoU >= 0.5 required: 105 / 128). The test split is not a blind estimate (it was looked at
before the final record), it has only 5 clips (approximate 95 % interval 84-99.7 %), and one test location is the
same place as a training location (without it: 100 / 103). **Main open item:** at the 3.5 m mission altitude the
probe appears about 0.4-0.5 times its median size in the photos (from the sim camera's geometry); test photos shrunk
to that scale give only about 41-69 % found, so new photos from mission altitude are needed. In the Gazebo sim (YOLO at 2.5, 3.5 and 5 m, the colour detector at 3.5 m),
the mission placed all 3 probes within about 6 cm of the probes' visual centres, with no false probes; the sim's bright
probe does not stress the detector.
**Blind tests, 9 Dec** (`results/blind_tests/`): on the 193 test photos, shuffled and run without the answers, v2 found
122 / 128 with 1 false alarm, against 64 / 128 and 15 false alarms for last year's colour detector; in 3 hidden sim
layouts it found 9 / 9 (median error 1.7 cm), against 4 / 9 and 5 false probes for last year's code.
Full records and caveats: `results/detector_v2/TEST.md`, `results/sim_tests/README.md`, `results/blind_tests/README.md`.

## How this builds on last year's work
`matlab/detectProbes_v1.m` is last year's ERC probe mission (Konrad Tokarek, July 2026), kept unchanged for the
comparisons. It flies four fixed points (0, +1.5, -1.5, 0 m east) at 3.5 m, finds the probe by colour, and turns
pixels into positions from ArUco marker 101. `matlab/probes_v2/detectProbes_v2.m` keeps that flight pattern and
marker, and changes three things:
- **The geometry.** v1 assumes the image axes point north and east; ours measures along the marker's own axes, so the
  drone's heading does not matter. On the recorded sim flyover, v1 as written reported 6 probes for 3 (3 false), median
  error 51 cm; ours 3 for 3, 3.7 cm (`results/v1_vs_v2/`).
- **The detector.** The YOLO model replaces the colour rule, which is kept as an option (`detectProbePixelsColour.m`).
- **The checks.** Fresh frames only (repeats skipped), Offboard checked before arming, and each probe must be seen
  from 2 waypoints.

`matlab/DroneControllerMATLAB.m` is the team's MATLAB class for flying the drone through ROS 2; the mission uses it
unchanged. The simulator itself (PX4, Gazebo world `ERC_test`, the drone handler) is the team's repository
[KNR-PW/Dron_symulacja](https://github.com/KNR-PW/Dron_symulacja); `sim.sh` runs it from a checkout at `~/Dron_symulacja`.

**Still open:** the mission assumes the camera points straight down (fine in the sim's hover, under 0.3 deg tilt); on
a real drone, 2-5 deg of tilt moves points by about 12-30 cm at 3.5 m, so the drone's roll and pitch should be used.

## Train the model (main part)
Everything runs in WSL 2 (Ubuntu 24.04). You need an NVIDIA GPU (driver installed on Windows), internet, about
10 GB of free disk. `./probe.sh` with no arguments lists every step.

**First time** (WSL 2 with Ubuntu 24.04 installed: `docs/setup_wsl.md` section 1). In the Ubuntu terminal, inside
WSL's own file system (not on `/mnt/c`):

```bash
sudo apt-get update && sudo apt-get install -y git unzip curl
git clone https://github.com/Rakietowiec/ERC2027_Probe_Detection.git ~/ERC2027_Probe_Detection
cd ~/ERC2027_Probe_Detection
sudo bash wsl_setup/04_host_prereqs.sh           # Python 3.10 and the other system packages (once)
./probe.sh setup                                 # Python environment with the versions v2 was trained with (~10 min)
```

**Then:**

```bash
./probe.sh data           # get the photos, rebuild the v2 dataset from the labels in the repo, check it
EPOCHS=3 ./probe.sh train # optional: a few-minute check that training works on your machine
./probe.sh train          # full training with the v2 recipe (~1 h on an RTX 2050); prints the run name
RUN=<run name> ./probe.sh evaluate   # score it on validation and compare it with v2, photo by photo
```

Or all of it in one go: `./probe.sh all` (data, train, evaluate with the comparison, export, and the MATLAB check if
MATLAB is installed). To check the published numbers without training: `./probe.sh reproduce`.

| Command | What it does | Needs |
|---|---|---|
| `./probe.sh setup` | Python environment (`~/yolo-venv`); reports whether a GPU, the pinned versions and MATLAB are there | internet |
| `./probe.sh data` | photos (release `probe-photos-v1`) -> dataset in `~/knr_probe/dataset`; integrity and duplicate checks, then a file-for-file check against the dataset v2 was trained on | the photos zip (below) |
| `./probe.sh train` | trains with `dataset_tools/train_obb.py` (the v2 recipe), runs saved in `~/yolo_runs/`, with the software versions used | GPU |
| `RUN=<name> ./probe.sh evaluate` | per-photo results and mistake sheets on validation, plus the paired comparison with v2; `TEST=1` adds the test split (score a new model on it once, after choosing it) | |
| `./probe.sh compare A.csv B.csv` | paired comparison of any two `per_photo.csv` files (`dataset_tools/compare_models.py`) | |
| `RUN=<name> ./probe.sh export` | ONNX for MATLAB (640x480) | |
| `./probe.sh matlab-check` | MATLAB detector vs Python on the same photos | MATLAB + ONNX add-on |
| `./probe.sh reproduce` | checks the published v2 numbers without training: data, evaluate (validation and test), MATLAB check | MATLAB for the last part |

Without `RUN=...`, evaluate, export and matlab-check use model v2 from `models/`.

**What to expect:** published v2 numbers are 133/143 markers found and 0/67 false alarms on validation, and 123/128
found and 1/65 false alarms on test. Training uses seed 0: on the laptop v2 was trained on (RTX 2050, the pinned
versions), a full `./probe.sh train` from a fresh copy of the repo came out bit-identical to v2, all 792 weight
tensors equal (`results/detector_v2/evidence/retrain_check_7dec.txt`). On other GPUs or package versions expect small
differences (`./probe.sh setup` warns about the versions); run-to-run noise between different seeds has not been
measured.

**Dataset check:** `./probe.sh data` builds the v2 dataset and checks every file against checksums
(`data/probe_photos/fingerprints/`, recorded on 7 Dec 2026) of the dataset rebuilt from the labels committed with v2;
for validation and test, the identity is confirmed by reproducing the training laptop's per-photo results.

**Photos:** they are not in git. They are attached to the release
https://github.com/Rakietowiec/ERC2027_Probe_Detection/releases/tag/probe-photos-v1 as `knr_probe_photos_v1.zip`
(78 MB; "v1" is the version of the photo package, not of the detector). `./probe.sh data` downloads it by itself. If
that fails (no internet in WSL, for example), download it from that page into your Windows Downloads folder (keep the
file name: a browser's `... (1).zip` is not found) and run the step again, or point to it:
`PHOTOS_ZIP_PATH=/path/to/knr_probe_photos_v1.zip ./probe.sh data`. The step checks the file's checksum before
unpacking.

**Labels:** the labels are in the repo (`data/probe_photos/`). Draft boxes were made first and every box was checked
by hand in CVAT. To label new photos, see `dataset_tools/README.md` ("How the labels were made") and `docs/setup_wsl.md` (CVAT).

**Settings** (environment variables, all optional):

| Variable | Default | What |
|---|---|---|
| `RUN` | (model v2) | training run to evaluate / export / check; `train` picks a name if empty |
| `EPOCHS`, `BATCH` | 150, 16 | training length and batch size (`BATCH=8` if the GPU runs out of memory) |
| `TEST` | 0 | `TEST=1` also scores the test split in `evaluate` (each time is logged in `~/knr_probe/test_split_log.txt`) |
| `KNR_WORK` | `~/knr_probe` | photos, dataset, evaluations, exported models |
| `YOLO_RUNS`, `YOLO_VENV` | `~/yolo_runs`, `~/yolo-venv` | training runs, Python environment |
| `PHOTOS_ZIP_PATH` | (searched) | where the photos zip is |
| `MATLAB` | (searched) | path to the MATLAB executable |

## Sim tests (optional)
`./sim.sh` tests the detector in the Gazebo sim. It needs MATLAB, the sim container and the team's sim repository
checked out at `~/Dron_symulacja` (`docs/setup_wsl.md` sections 2-8).
Everything also runs through the one script: `./probe.sh sim <step>` is the same as `./sim.sh <step>`.

| Command | What it does |
|---|---|
| `./sim.sh check` | what is installed |
| `./sim.sh offline` | recorded sim flyover: colour detector vs YOLO against the Gazebo truth (MATLAB only) |
| `./sim.sh start` | (re)start the sim in 4 windows and wait for "Ready for takeoff" |
| `./sim.sh live [yolo\|colour] [altitude]` | fly the scan mission (default yolo 3.5), then draw the proof: boxes, marker, positions and a map |
| `./sim.sh stop` | stop the sim |

`RUN=<name>` makes it use a model you trained and exported. Results: `results/sim_tests/README.md`; blind tests
(probes moved to random hidden spots): `results/blind_tests/README.md`.

**Full setup** of WSL, Docker, the sim, MATLAB and CVAT: `docs/setup_wsl.md` (scripts in `wsl_setup/`).

## Where things are
| Path | What |
|---|---|
| `probe.sh` | train and check the model |
| `sim.sh` | sim tests |
| `data/probe_photos/` | labels (CVAT, Ultralytics OBB format), manifests, exclusions, dataset checksums, dataset summary |
| `data/flyover1/` | a recorded sim flight (36 frames + camera matrix + true probe positions) for offline scoring |
| `dataset_tools/` | organise new photos, build and verify the dataset, train, evaluate, compare models, draft labels, scale test |
| `models/` | detector v2: `probe_obb_v2.pt` (Ultralytics) and `probe_obb_v2_480x640.onnx` (MATLAB) |
| `matlab/probes_v2/` | the mission: marker geometry, clustering, sectors, YOLO and colour detectors, sim evaluation |
| `matlab/detectProbes_v1.m`, `matlab/DroneControllerMATLAB.m` | last year's mission (for comparison) and the team's drone controller |
| `results/` | training, test and sim records, per-photo evidence, last year's code vs ours, blind tests (`results/README.md`) |
| `wsl_setup/`, `docs/setup_wsl.md` | environment setup and the sim window scripts |
