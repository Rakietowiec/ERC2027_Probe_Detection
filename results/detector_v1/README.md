# Detector v1 (5 Dec 2026)

YOLO26n-OBB (nano), pretrained on DOTA, trained on the train split only (20 locations: 468 marker photos,
191 negatives). `dataset_tools/train_obb.py` defaults: imgsz 640, rotation 180 deg, up-down and left-right flips,
up to 150 epochs, patience 40. Stopped at epoch 114, best at epoch 74 (26 min on an RTX 2050).

Validation (4 locations, 95 marker photos, 39 negatives), best.pt:
- Ultralytics: mAP50 0.836, mAP50-95 0.506, P 0.893, R 0.832
- Per photo (`dataset_tools/eval_obb.py`, conf 0.25): 83 hit (IoU >= 0.5), 6 right place but box off
  (IoU 0.37-0.49, the rod is 5-8 px wide so a 2 px shift halves IoU), 6 missed (5 on the sunlit S4 validation clip `slupek_1` (bollards on grass), 1 behind
  a drone leg), 1 false positive in 39 negatives (near-black S2 dusk frame).
Test split not evaluated (kept for the final model).

Used to draft boxes on the 661 recovered photos (`data/probe_photos/recovered_manifest.csv`): 374 of 404
marker photos got a box; checked by eye, 2 wrong boxes removed (a post edge, a curved stick), 3 flagged.

After review in CVAT, the recovered photos' final labels have 388 boxes; 16 marker photos with no visible marker are excluded (388 + 16 = 404).

Training curves (Ultralytics' own plot): [results.png](results.png).
