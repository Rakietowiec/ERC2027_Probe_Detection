% Run detectProbePixelsYolo (default options, as deployed) on every .jpg in a folder and save the top detection per
% photo, so dataset_tools/eval_obb.py can score the MATLAB/ONNX path with the same code as the Python model:
%   python3 dataset_tools/eval_obb.py PRED.csv DATA_YAML --split test
% Columns: image, n (detections kept, up to 5), conf, x1..y4 (top detection's corners in Ultralytics pixel
% coordinates, i.e. MATLAB coordinates minus 0.5).
%   env YOLO_IMG_DIR  folder of photos;  env YOLO_PRED_CSV  output CSV
d = getenv('YOLO_IMG_DIR'); out = getenv('YOLO_PRED_CSV');
addpath(fileparts(fileparts(mfilename('fullpath'))));
f = dir(fullfile(d, '*.jpg')); [~, k] = sort({f.name}); f = f(k);
fid = fopen(out, 'w'); fprintf(fid, 'image,n,conf,x1,y1,x2,y2,x3,y3,x4,y4\n'); t0 = tic;
for i = 1:numel(f)
    [~, c, s] = detectProbePixelsYolo(imread(fullfile(d, f(i).name)));
    if isempty(s), fprintf(fid, '%s,0,0%s\n', f(i).name, repmat(',', 1, 8));
    else, fprintf(fid, '%s,%d,%.4f%s\n', f(i).name, numel(s), s(1), sprintf(',%.3f', c(1, :) - 0.5));
    end
end
fclose(fid); fprintf('%d photos, %.0f ms each -> %s\n', numel(f), 1000 * toc(t0) / numel(f), out);
