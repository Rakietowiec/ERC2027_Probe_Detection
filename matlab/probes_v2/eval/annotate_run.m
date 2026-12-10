% annotate_run.m - visual proof of what the detector and the geometry did on a set of saved sim frames.
% For every frame: the detector's own boxes (red) with confidence, the ArUco marker 101 outline (cyan), and the
% position each detection turns into (N/E in metres from the marker). Then a top-view map of every detection against
% the Gazebo truth, and detections.csv / summary.txt. The detector and the geometry see only the image and the camera
% matrix; the Gazebo truth is read only to draw the map and compute the errors.
%   env KNR_FRAMES   folder of saved frames (*.png, e.g. detectProbes_v2 saveDir)
%       KNR_OUT      output folder
%       KNR_DETECTOR yolo | colour
%       KNR_FLYOVER  folder with meta.mat (camera matrix K) and gz_poses.txt (Gazebo truth), e.g. data/flyover1
%       KNR_MODEL    optional .onnx for the YOLO detector (default: models/probe_obb_v2_480x640.onnx)
%       KNR_MIN_WAYPOINTS  optional, distinct waypoints a probe needs (default 2, as detectProbes_v2; frames
%                    named v2_<waypoint>_<frame>.png; other names count as one waypoint each)
here = fileparts(mfilename('fullpath')); addpath(fileparts(here));
fr = getenv('KNR_FRAMES'); out = getenv('KNR_OUT'); fly = getenv('KNR_FLYOVER');
if ~exist(out, 'dir'), mkdir(out); end
S = load(fullfile(fly, 'meta.mat')); K = S.K;
gt = readGT(fullfile(fly, 'gz_poses.txt')); GT = [[gt.N]' [gt.E]'];
yolo = strcmpi(getenv('KNR_DETECTOR'), 'yolo'); detName = 'colour'; if yolo, detName = 'YOLO v2'; end
f = dir(fullfile(fr, '*.png')); allNE = zeros(0, 2); allWP = zeros(0, 1); nMarker = 0;
minWp = str2double(getenv('KNR_MIN_WAYPOINTS')); if isnan(minWp), minWp = 2; end   % as detectProbes_v2
fid = fopen(fullfile(out, 'detections.csv'), 'w');
fprintf(fid, 'frame,marker_found,height_m,px_x,px_y,score,N_m,E_m,nearest_probe,error_m\n');
for i = 1:numel(f)
    I = imread(fullfile(fr, f(i).name));
    mo = struct(); if ~isempty(getenv('KNR_MODEL')), mo.model = getenv('KNR_MODEL'); end
    if yolo, [c, corners, sc] = detectProbePixelsYolo(I, mo);
    else, c = detectProbePixelsColour(I); corners = []; sc = nan(size(c, 1), 1);
    end
    [ne, info] = locateProbesInFrame(I, K, struct('detector', @(J) c));   % geometry on exactly these detections
    nMarker = nMarker + info.markerFound;
    A = I;
    try
        [ids, locs] = readArucoMarker(I, "DICT_ARUCO_ORIGINAL"); k = find(ids == 101, 1);
        if ~isempty(k)
            A = insertShape(A, 'Polygon', reshape(locs(:, :, k)', 1, []), 'Color', 'cyan', 'LineWidth', 4);
            A = insertText(A, min(locs(:, :, k)) + [0 -45], 'marker 101', 'FontSize', 24, 'BoxColor', 'cyan');
        end
    catch
    end
    for k = 1:size(c, 1)
        if ~isempty(corners), A = insertShape(A, 'Polygon', corners(k, :), 'Color', 'red', 'LineWidth', 4); end
        A = insertMarker(A, c(k, :), 'x', 'Color', 'red', 'Size', 14);
        lbl = sprintf('conf %.2f', sc(k)); nearest = ''; err = NaN;
        if info.markerFound && size(ne, 1) >= k
            [err, j] = min(hypot(GT(:, 1) - ne(k, 1), GT(:, 2) - ne(k, 2))); nearest = gt(j).name;
            lbl = sprintf('conf %.2f  N%+.2f E%+.2f m  (%s, %.1f cm off)', sc(k), ne(k, 1), ne(k, 2), nearest, 100 * err);
            allNE(end + 1, :) = ne(k, :); %#ok<SAGROW>
            wpTok = regexp(f(i).name, '^v2_(\d+)_', 'tokens', 'once'); if isempty(wpTok), wpTok = {num2str(i)}; end
            allWP(end + 1, 1) = str2double(wpTok{1}); %#ok<SAGROW>
            fprintf(fid, '%s,1,%.3f,%.1f,%.1f,%.3f,%.3f,%.3f,%s,%.3f\n', f(i).name, info.heightM, c(k, 1), c(k, 2), sc(k), ne(k, 1), ne(k, 2), nearest, err);
        else
            fprintf(fid, '%s,%d,,%.1f,%.1f,%.3f,,,,\n', f(i).name, info.markerFound, c(k, 1), c(k, 2), sc(k));
        end
        A = insertText(A, c(k, :) + [20 -20], lbl, 'FontSize', 24, 'BoxColor', 'red', 'TextColor', 'white');
    end
    A = insertText(A, [10 10], sprintf('%s | detector: %s | %d detections | marker found: %d | height %.2f m', ...
        f(i).name, detName, size(c, 1), info.markerFound, info.heightM), 'FontSize', 28);
    imwrite(imresize(A, 0.5), fullfile(out, ['annot_' f(i).name]));
end
fclose(fid);

P = clusterProbes(allNE, [], [], allWP, minWp);
fig = figure('Visible', 'off', 'Position', [0 0 760 760]); hold on; axis equal; box on; grid on;
scatter(allNE(:, 2), allNE(:, 1), 30, [0.85 0.2 0.1], 'filled', 'MarkerFaceAlpha', 0.5, 'DisplayName', 'single-frame detection');
if ~isempty(P), plot([P.E], [P.N], 'bo', 'MarkerSize', 16, 'LineWidth', 1.5, 'DisplayName', 'reported probe (cluster)'); end
plot(GT(:, 2), GT(:, 1), 'kp', 'MarkerSize', 18, 'MarkerFaceColor', [1 .85 0], 'DisplayName', 'true probe (Gazebo)');
plot(0, 0, 'ks', 'MarkerSize', 10, 'MarkerFaceColor', 'k', 'DisplayName', 'marker 101');
xlim([-2 2]); ylim([-2 2]); xlabel('East [m]'); ylabel('North [m]'); legend('Location', 'southoutside', 'NumColumns', 2);
L = {sprintf('%s: %d frames, %d with marker, %d detections, %d probes reported', detName, numel(f), nMarker, size(allNE, 1), numel(P))};
for i = 1:numel(P)
    [e, j] = min(hypot(GT(:, 1) - P(i).N, GT(:, 2) - P(i).E));
    L{end + 1} = sprintf('reported N%+.3f E%+.3f (%d detections, %d waypoints, sector %s) -> %s, error %.1f cm', P(i).N, P(i).E, P(i).n, P(i).nGroups, probeSector(P(i).E, P(i).N), gt(j).name, 100 * e); %#ok<SAGROW>
end
title(L{1}); exportgraphics(fig, fullfile(out, 'map.png'), 'Resolution', 110);
writelines(string(L(:)), fullfile(out, 'summary.txt')); fprintf('%s\n', L{:});

function gt = readGT(file)   % same as eval_flyover.m: top-view visual centre of each probe from gz model poses
    txt = fileread(file);
    tok = regexp(txt, 'Name: (probe_\d+)\s*\n[^\n]*\n\s*\[([^\]]+)\]\s*\n\s*\[([^\]]+)\]', 'tokens');
    gt = struct('name', {}, 'N', {}, 'E', {});
    for i = 1:numel(tok)
        xyz = sscanf(tok{i}{2}, '%f')'; rpy = sscanf(tok{i}{3}, '%f')';
        cr = cos(rpy(1)); sr = sin(rpy(1)); cp = cos(rpy(2)); sp = sin(rpy(2)); cy = cos(rpy(3)); sy = sin(rpy(3));
        Rm = [cy -sy 0; sy cy 0; 0 0 1] * [cp 0 sp; 0 1 0; -sp 0 cp] * [1 0 0; 0 cr -sr; 0 sr cr];
        c = xyz' + Rm * [0; 0; -0.097];
        gt(end + 1) = struct('name', tok{i}{1}, 'N', c(2), 'E', c(1)); %#ok<AGROW>
    end
end
