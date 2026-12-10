# Detector v2 (5 Dec 2026)

Same model and settings as v1 (YOLO26n-OBB, `train_obb.py` defaults), trained on the train split with the
recovered frames added: 767 marker photos + 394 negatives (v1: 468 + 191). Ran the full 150 epochs (best
validation mAP50-95 at epoch 111, then no gain for 39 epochs), 56 min on an RTX 2050.

Training curves (Ultralytics' own plot): [results.png](results.png).
- **Top row:** training losses per epoch.
- **Bottom row:** validation losses and metrics per epoch.
- **What to read off:** validation mAP50-95 rises until about epoch 110 and then flattens; best.pt is the epoch with the highest value.
- **Sudden drop in the training losses near epoch 140:** Ultralytics turns mosaic augmentation off for the last 10 epochs. It is not a change in the data.

## v1 vs v2 on the same validation set (ds_v2 val: 4 locations, 143 marker photos, 67 negatives)
Per photo, `eval_obb.py`, conf 0.25 (found = box overlaps the marker; "hit" = IoU >= 0.5):

| | v1 | v2 |
|---|---|---|
| markers found, all val | 128 / 143 | **133 / 143** |
| false alarms on negatives | 2 / 67 | **0 / 67** |
| original photos only (labels not drafted by v1) | 89 / 95, 1 false alarm | **90 / 95, 0 false alarms** |
| recovered photos (labels drafted by v1, biased to v1) | 39 / 48 | **43 / 48** |
| S4 (harsh sun) | 22 / 36 | **28 / 36** |
| median IoU, original photos | 0.81 | 0.80 |
| Ultralytics mAP50 / mAP50-95 | 0.844 / **0.552** | **0.879** / 0.529 |
| precision / recall | 0.874 / 0.846 | **0.943 / 0.853** |

v1's higher mAP50-95 holds on the original photos too (0.506 vs 0.484, separate check, 6 Dec 2026); the 76 recovered
val photos, whose labels began as v1 drafts (median IoU 1.00 for v1 there), widen it (0.725 vs 0.643). Median IoU on
original photos: 0.81 vs 0.80.

**Correction (6 Dec 2026, separate check):** on the original photos, whose labels were not drafted by v1, v1 and v2
are not measurably different (89 vs 90 of 95 found, 1 vs 0 false alarms). The recovered photos' labels are v1's
drafts kept almost unchanged, so v1's result there is largely fixed by how they were made; the gap in the pooled
numbers comes mostly from them. Also, the same v2 weights run through the ONNX file (640x640 input, as MATLAB then used it)
instead of Ultralytics (640x480) give 130/143 found and 1 false alarm on val. That gap was a systematic effect of the
square export's grey bands, not noise: since 6 Dec 2026 MATLAB uses a 640x480 export, which matches Ultralytics on val
(same 133 photos found, 0 false alarms).

Remaining v2 misses: 8 on the sunlit S4 post clip (marker near the frame top beside the yellow/black post),
1 small marker at the top edge on leaves (S1 spot5), 1 behind a drone leg (S3). "Loose" boxes (IoU 0.41-0.48)
are visually on the marker. Most are boxes about twice as wide as narrow labels at the same centre (IoU about 0.5),
so the S4 rod-versus-shadow labelling problem was already visible on validation.
Test result: [TEST.md](TEST.md).
The "sunlit S4 post clip" is the S4 validation location `slupek_1` (bollards on grass), not the S4 `trawa` training location.

Note: batched prediction gave empty results after the first photo of each batch in one run (v1 on ds_v2 val);
`eval_obb.py` now predicts one photo per call. v1's numbers were re-checked and match its earlier evaluation.
