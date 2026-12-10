function run_yolo_batch(codeDir, modelFile, imgDir, outCsv)
%RUN_YOLO_BATCH Detector 3: detectProbePixelsYolo with its defaults on every .jpg in imgDir.
%   Only opts.model is set (the default path ../../models/... does not exist in this package).
%   cx,cy = returned centre - 0.5 (continuous image coordinates); cx_matlab,cy_matlab = raw output; corners same shift.
addpath(codeDir);
opts = struct('model', modelFile);
d = dir(fullfile(imgDir, '*.jpg')); names = sort({d.name});
fid = fopen(outCsv, 'w');
fprintf(fid, 'image,detector,cx,cy,conf,cx_matlab,cy_matlab,x1,y1,x2,y2,x3,y3,x4,y4\n');
n = 0; t0 = tic;
for k = 1:numel(names)
    I = imread(fullfile(imgDir, names{k}));
    [c, corners, s] = detectProbePixelsYolo(I, opts);
    for i = 1:size(c, 1)
        fprintf(fid, '%s,yolo_v2_matlab,%.4f,%.4f,%.5f,%.4f,%.4f', names{k}, c(i,1)-0.5, c(i,2)-0.5, s(i), c(i,1), c(i,2));
        fprintf(fid, ',%.4f', corners(i,:) - 0.5); fprintf(fid, '\n'); n = n + 1;
    end
    if mod(k, 20) == 0, fprintf('%d/%d %.0fs\n', k, numel(names), toc(t0)); end
end
fclose(fid);
fprintf('yolo_v2_matlab: %d images, %d rows -> %s\n', numel(names), n, outCsv);
end
