# Evidence behind the detector numbers

Per-photo results written by `dataset_tools/eval_obb.py` (one row per photo: outcome, confidence, IoU, centre error),
copied from the training laptop unless noted. Outcomes: `hit` (box IoU >= 0.5), `loose` (overlaps, IoU < 0.5),
`miss`, `ok_neg` (no detection on a photo with no marker), `false_pos` (a detection on a photo with no marker).
"Found" in the READMEs = hit + loose.

| Folder | Model, split | Headline it backs |
|---|---|---|
| `v2_val/` | v2 on validation (210 photos), laptop GPU, 5 Dec (older file format: no `centre_px`/`extra` columns) | 133/143 found, 0/67 false alarms (`../README.md`) |
| `v2_val_current/` | the same, re-run on CPU on 7 Dec with the current `eval_obb.py` (identical outcomes; confidences differ from the GPU run in the last digits) | use this one with `./probe.sh compare` |
| `v1_val/` | v1 on the same validation photos (older file format) | 128/143, 2/67 |
| `v2b_val/` | v2 retrained with the same seed (noise control), current format | identical to v2 |
| `v2_test/` | v2 on the current test split (193 photos); re-run on CPU from a fresh clone with `./probe.sh reproduce` on 7 Dec 2026 (same outcomes as the laptop's GPU run) | 123/128 found, 1/65 false alarms (`../TEST.md`) |
| `v2_test_matlab/` | v2 on the current test split through MATLAB exactly as the mission runs it (`matlab/probes_v2/eval/yolo_predict_folder.m` on the training laptop, 7 Dec 2026; `matlab_test_pred.csv` = its raw predictions, scored by `eval_obb.py`) | 122/128 found, 115 with the centre within 5 px, 1/65 false alarms (`../TEST.md`) |
| `retrain_check_7dec.txt` | a full `./probe.sh train` from a fresh copy of the repo on the training laptop, 7 Dec 2026 | the retrain came out bit-identical to v2 (792/792 tensors), with the same validation results |
| `v2_test_first_run/` | v2 on the test split as first run on 5 Dec (226 photos, before the 6 Dec removal recorded in `../TEST.md`; older format) | 123/161; the 193 shared photos have the same outcome as in `v2_test/` |
| `scale_test_v2_test.txt` | v2 on test photos shrunk to 0.75-0.4 of their size (`dataset_tools/scale_test.py`, 7 Dec 2026) | "about 41-69 % found at mission scale" |
| `pip_freeze_yolo-venv.txt`, `training_environment.txt` | the Python environment, torch/CUDA build and GPU the detectors were trained with | reproducibility |

Re-create the v2 files: `./probe.sh data`, then `./probe.sh evaluate` (`TEST=1` for the test split). The v1 and v2b
weights are not in the repo, so their files can only be checked against each other, not re-created. `./probe.sh compare`
skips the criteria an older-format file lacks.
