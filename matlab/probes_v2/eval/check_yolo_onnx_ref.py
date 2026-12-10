"""Reference detections for check_yolo_onnx.m: Ultralytics top-1 OBB centre per photo (one photo per call).

    python3 check_yolo_onnx_ref.py WEIGHTS.pt IMAGE_DIR OUT.csv [--n 40] [--same-pixels DIR]
Centres are Ultralytics pixel coordinates (0 = left edge of the first pixel); MATLAB adds 0.5.
--same-pixels DIR first resizes each photo as Ultralytics does (OpenCV bilinear) and saves it as PNG in DIR; run
check_yolo_onnx.m with YOLO_IMG_DIR=DIR, so both sides see identical pixels and only the network is compared.
"""
import argparse, os, cv2
from ultralytics import YOLO
ap = argparse.ArgumentParser(); ap.add_argument('weights'); ap.add_argument('images'); ap.add_argument('out')
ap.add_argument('--n', type=int, default=40); ap.add_argument('--same-pixels', metavar='DIR'); a = ap.parse_args()
names = sorted(f for f in os.listdir(a.images) if f.endswith(('.jpg', '.png')))
step = max(1, len(names) // a.n); names = names[::step][:a.n]
if a.same_pixels:                                  # Ultralytics LetterBox resize, done once for both sides
    os.makedirs(a.same_pixels, exist_ok=True)
    for n in names:
        im = cv2.imread(os.path.join(a.images, n)); h, w = im.shape[:2]; r = min(640 / h, 640 / w)
        cv2.imwrite(os.path.join(a.same_pixels, n[:-4] + '.png'), cv2.resize(im, (round(w * r), round(h * r)), interpolation=cv2.INTER_LINEAR))
    a.images, names = a.same_pixels, [n[:-4] + '.png' for n in names]
m = YOLO(a.weights)
with open(a.out, 'w') as f:
    f.write('image,cx,cy,conf\n')
    for n in names:
        r = m.predict(os.path.join(a.images, n), imgsz=640, conf=0.25, max_det=1, verbose=False)[0]
        if r.obb is not None and len(r.obb):
            cx, cy = r.obb.xywhr[0, :2].tolist(); f.write(f'{n},{cx:.3f},{cy:.3f},{float(r.obb.conf[0]):.3f}\n')
        else:
            f.write(f'{n},NaN,NaN,NaN\n')
print('wrote', a.out, len(names), 'photos')
