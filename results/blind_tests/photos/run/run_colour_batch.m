function run_colour_batch(funcName, imgDir, detName, outCsv)
%RUN_COLOUR_BATCH Apply a colour detector to every .jpg in imgDir at native size; one row per blob centroid.
%   cx,cy = MATLAB centroid - 0.5 (continuous image coordinates, the frame of the OBB labels);
%   cx_matlab,cy_matlab = raw regionprops centroid (1-based pixel centres).
fh = str2func(funcName);
d = dir(fullfile(imgDir, '*.jpg')); names = sort({d.name});
fid = fopen(outCsv, 'w'); fprintf(fid, 'image,detector,cx,cy,cx_matlab,cy_matlab\n');
n = 0;
for k = 1:numel(names)
    I = imread(fullfile(imgDir, names{k}));
    c = fh(I);
    for i = 1:size(c, 1)
        fprintf(fid, '%s,%s,%.4f,%.4f,%.4f,%.4f\n', names{k}, detName, c(i,1)-0.5, c(i,2)-0.5, c(i,1), c(i,2)); n = n + 1;
    end
end
fclose(fid);
fprintf('%s: %d images, %d rows -> %s\n', detName, numel(names), n, outCsv);
end
