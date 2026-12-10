% Does detectProbePixelsYolo (MATLAB, ONNX) give the same detections as Ultralytics (Python, best.pt)?
% Reads a CSV written by check_yolo_onnx_ref.py (image, cx, cy, conf from Ultralytics, one photo per call)
% and runs the MATLAB detector on the same photos. Pass: centres within 0.5 px, same photos detected.
% Compares the top detection's centre and confidence. Run it twice:
%   1. reference made with check_yolo_onnx_ref.py --same-pixels DIR, and YOLO_IMG_DIR=DIR: identical pixels on both
%      sides, so this tests the network port alone (6 Dec 2026, 210 val photos: max 0.006 px, confidence 0.0014);
%   2. on the photos as they are: also includes MATLAB's and OpenCV's bilinear resize rounding differently and
%      MATLAB's single scale for mapping boxes back (Ultralytics uses one per axis) (6 Dec 2026: same 133 photos
%      detected, median 0.09 px, max 0.62 px on 2 photos, confidence up to 0.051; logs in eval/logs/).
% Limits: 507x380 photos only (no extra resize, no 16:9 or sim images).
%   env YOLO_REF_CSV  path to the reference CSV;  env YOLO_IMG_DIR  folder of the photos
ref = readtable(getenv('YOLO_REF_CSV'), 'TextType', 'string', 'Delimiter', ',');
d = getenv('YOLO_IMG_DIR');
addpath(fileparts(fileparts(mfilename('fullpath'))));
o = struct('workWidth', []); if ~isempty(getenv('YOLO_MODEL')), o.model = getenv('YOLO_MODEL'); end   % env YOLO_MODEL: another .onnx                      % photos are already 507 wide: no extra resize (works since the 6 Dec getOpt fix)
t0 = tic; err = nan(height(ref), 1); dconf = nan(height(ref), 1); both = 0; onlyPy = 0; onlyMat = 0;
for i = 1:height(ref)
    I = imread(fullfile(d, ref.image(i)));
    [c, ~, s] = detectProbePixelsYolo(I, o);
    hasPy = ~isnan(ref.cx(i)); hasMat = ~isempty(c);
    if hasPy && hasMat
        both = both + 1; err(i) = hypot(c(1,1) - (ref.cx(i) + 0.5), c(1,2) - (ref.cy(i) + 0.5)); dconf(i) = abs(s(1) - ref.conf(i));
    elseif hasPy, onlyPy = onlyPy + 1;
    elseif hasMat, onlyMat = onlyMat + 1;
    end
end
fprintf('photos %d | detected by both %d, only Python %d, only MATLAB %d\n', height(ref), both, onlyPy, onlyMat);
fprintf('centre difference MATLAB vs Python (px): median %.3f, max %.3f\n', median(err, 'omitnan'), max(err));
fprintf('confidence difference: median %.4f, max %.4f\n', median(dconf, 'omitnan'), max(dconf));
[~, k] = sort(err, 'descend', 'MissingPlacement', 'last');
for j = k(1:min(5, both))', fprintf('  worst: %s  %.3f px, conf %.3f\n', ref.image(j), err(j), ref.conf(j)); end
fprintf('MATLAB time per photo: %.0f ms (first call includes loading the network)\n', 1000 * toc(t0) / height(ref));
ok = onlyPy == 0 && onlyMat == 0 && max(err) < 0.5;
fprintf('%s\n', string(ok) + " -> " + ternary(ok, "MATLAB DETECTOR MATCHES PYTHON", "MISMATCH, see above (on original photos, resize rounding alone gives up to ~0.6 px: compare with a --same-pixels run)"));
function s = ternary(c, a, b), if c, s = a; else, s = b; end, end
