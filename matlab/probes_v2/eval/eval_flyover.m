% eval_flyover.m - score probe localisation on a recorded sim flyover.
% Baseline = detectProbes_v1 maths verbatim. v2 = probes_v2/ functions (the code you run).
% Both use the same colour detector, so the difference is geometry + clustering.
% Reads data/flyover1 (or $KNR_FLYOVER), writes results/eval_results.mat + results/eval_flyover.png (or to $KNR_OUT).
% KNR_DETECTOR=yolo runs the v2 rows with detectProbePixelsYolo instead (baseline stays colour) and writes
% results/eval_results_yolo.mat + results/eval_flyover_yolo.png.
here    = fileparts(mfilename('fullpath'));                 % matlab/probes_v2/eval
repo    = fileparts(fileparts(fileparts(here)));              % repo root
addpath(fileparts(here));                                     % matlab/probes_v2
dataDir = getenv('KNR_FLYOVER');                              % override: export KNR_FLYOVER=/path/to/flyover
if isempty(dataDir), dataDir = fullfile(repo, 'data', 'flyover1'); end
outDir  = getenv('KNR_OUT'); if isempty(outDir), outDir = fullfile(repo, 'results'); end   % override: export KNR_OUT=/folder
if ~exist(outDir, 'dir'), mkdir(outDir); end
if strcmpi(getenv('KNR_DETECTOR'), 'yolo'), sfx = '_yolo';
    if isempty(getenv('KNR_MODEL')), detector = @detectProbePixelsYolo;
    else, detector = @(I) detectProbePixelsYolo(I, struct('model', getenv('KNR_MODEL'))); end
else, detector = @detectProbePixelsColour; sfx = ''; end
fprintf('v2 detector: %s\n', func2str(detector));
S = load(fullfile(dataDir, 'meta.mat')); frames = S.frames; K = S.K;

gt = readGroundTruth(fullfile(dataDir, 'gz_poses.txt'));
GT = [[gt.N]' [gt.E]'];
fprintf('\nGround truth (visual centre of each probe, metres from marker 101):\n');
for i = 1:numel(gt), fprintf('  %s  N=%+.3f E=%+.3f  sector %s\n', gt(i).name, gt(i).N, gt(i).E, probeSector(gt(i).E, gt(i).N)); end

det.baseline = zeros(0,2); seg.baseline = {}; det.v2 = zeros(0,2); seg.v2 = {}; det.v2pose = zeros(0,2); seg.v2pose = {};
diag = zeros(0, 6);   % frame, tilt from marker, telemetry tilt, height, max v2pose err, max v2 err
markerB = false(1, numel(frames)); markerV = strings(1, numel(frames));
for f = 1:numel(frames)
    I = imread(fullfile(dataDir, frames(f).file));
    [ne, ok] = baselineFrame(I);  markerB(f) = ok;
    det.baseline = [det.baseline; ne]; seg.baseline = [seg.baseline; repmat({frames(f).seg}, size(ne,1), 1)];
    [ne, info] = locateProbesInFrame(I, K, struct('detector', detector)); markerV(f) = info.markerRes;
    det.v2 = [det.v2; ne]; seg.v2 = [seg.v2; repmat({frames(f).seg}, size(ne,1), 1)];
    [neP, infoP] = locateProbesInFrame(I, K, struct('geometry', "pose", 'detector', detector));
    det.v2pose = [det.v2pose; neP]; seg.v2pose = [seg.v2pose; repmat({frames(f).seg}, size(neP,1), 1)];
    if info.markerFound
        tel = frames(f).tel; telTilt = acosd(cos(tel.roll) * cos(tel.pitch));
        eP = max([min(pd2(neP, GT), [], 2); 0]); eL = max([min(pd2(ne, GT), [], 2); 0]);
        diag(end+1, :) = [f, info.tiltDeg, telTilt, info.heightM, eP, eL]; %#ok<SAGROW>
    end
end
fprintf('\nframes: %d | marker found: baseline %d, v2 %d (full-res %d, half-res fallback %d)\n', numel(frames), ...
    sum(markerB), sum(markerV ~= ""), sum(markerV == "full"), sum(markerV == "half"));

% baseline with its best possible axis flip (generous: v1 has a "tune the sign" comment)
maps = {[1 0; 0 1], [-1 0; 0 1], [1 0; 0 -1], [-1 0; 0 -1], [0 1; 1 0], [0 -1; 1 0], [0 1; -1 0], [0 -1; -1 0]};
best = inf;
for j = 1:8
    e = median(min(pd2((maps{j} * det.baseline')', GT), [], 2));
    if e < best, best = e; det.baseline_bestaxes = (maps{j} * det.baseline')'; end
end
seg.baseline_bestaxes = seg.baseline;

R.baseline          = scoreIt(det.baseline,          seg.baseline,          GT, gt, @(x) clusterV1(x));
R.baseline_bestaxes = scoreIt(det.baseline_bestaxes, seg.baseline_bestaxes, GT, gt, @(x) clusterV1(x));
R.v2                = scoreIt(det.v2,                seg.v2,                GT, gt, @(x) clusterProbes(x));
R.v2pose            = scoreIt(det.v2pose,            seg.v2pose,            GT, gt, @(x) clusterProbes(x));
names = {'baseline', 'Baseline as written (detectProbes_v1)'; 'baseline_bestaxes', 'Baseline, best axis flip'; 'v2pose', 'v2, full marker pose (geometry=pose)'; 'v2', 'v2, level camera + marker yaw (default)'};

fprintf('\n================ RESULTS ================\n');
for q = 1:size(names, 1)
    r = R.(names{q,1});
    fprintf('\n--- %s\n', names{q,2});
    fprintf('  per-frame detections: %d | median error %.3f m | 90th pct %.3f m | >0.5 m off: %d\n', r.nDet, r.medErr, r.p90Err, r.nFalse);
    for s = 1:numel(r.segNames)
        fprintf('    %-14s median %.3f m (n=%d within 0.5 m, %d further)\n', r.segNames{s}, r.segMed(s), r.segN(s), r.segFar(s));
    end
    fprintf('  reported probes: %d (true 3) -> %d correct, %d missed, %d phantom\n', numel(r.P), r.nFound, r.nMissed, r.nExtra);
    for i = 1:numel(gt)
        if isnan(r.probeErr(i)), fprintf('    %s: MISSED\n', gt(i).name);
        else, fprintf('    %s: error %.3f m, sector %-2s (true %s)\n', gt(i).name, r.probeErr(i), r.probeSector{i}, probeSector(gt(i).E, gt(i).N)); end
    end
    for x = 1:numel(r.extra), fprintf('    phantom: N=%+.2f E=%+.2f (%d detections, sector %s)\n', r.extra(x).N, r.extra(x).E, r.extra(x).n, probeSector(r.extra(x).E, r.extra(x).N)); end
end
fprintf('\nPer-frame diagnosis (frame | camera tilt from marker | drone tilt from IMU | height | worst error pose-mode | worst error level-mode):\n');
for k = 1:size(diag, 1), fprintf('  f%03d  %5.1f deg  %4.1f deg  %.2f m  %.3f m  %.3f m\n', diag(k,:)); end
fprintf('correlation(marker tilt, pose-mode worst error) = %.2f\n', corr1(diag(:,2), diag(:,5)));
save(fullfile(outDir, ['eval_results' sfx '.mat']), 'R', 'det', 'seg', 'GT', 'gt', 'diag');

% ---- figure ----
fig = figure('Visible', 'off', 'Position', [0 0 1500 640]);
pick = {'baseline', 'v2'}; ttl = {'Baseline (detectProbes\_v1)', 'v2 (level camera + marker yaw)'};
segNames = unique(seg.v2); cols = [0.0 0.45 0.74; 0.85 0.33 0.10; 0.47 0.67 0.19];
for q = 1:2
    subplot(1, 2, q); hold on; axis equal; box on;
    for g = -2:0.5:2, plot([g g], [-2 2], 'Color', [.9 .9 .9], 'HandleVisibility', 'off'); plot([-2 2], [g g], 'Color', [.9 .9 .9], 'HandleVisibility', 'off'); end
    r = R.(pick{q}); D = det.(pick{q}); Sg = seg.(pick{q});
    for s = 1:numel(segNames)
        sel = strcmp(Sg, segNames{s});
        scatter(D(sel,2), D(sel,1), 16, cols(s,:), 'filled', 'MarkerFaceAlpha', 0.55, 'DisplayName', strrep(segNames{s}, '_', ' '));
    end
    if ~isempty(r.P), plot([r.P.E], [r.P.N], 'ko', 'MarkerSize', 13, 'LineWidth', 1.5, 'DisplayName', 'reported probe'); end
    plot(GT(:,2), GT(:,1), 'kp', 'MarkerSize', 15, 'MarkerFaceColor', [1 .85 0], 'DisplayName', 'true probe');
    plot(0, 0, 'ks', 'MarkerSize', 9, 'MarkerFaceColor', 'k', 'DisplayName', 'marker 101');
    xlim([-2 2]); ylim([-2 2]); xlabel('East [m]'); ylabel('North [m]');
    title(sprintf('%s\nmedian error %.2f m, %d reported (%d phantom)', ttl{q}, r.medErr, numel(r.P), r.nExtra));
    legend('Location', 'southoutside', 'NumColumns', 3);
end
exportgraphics(fig, fullfile(outDir, ['eval_flyover' sfx '.png']), 'Resolution', 110);
fprintf('\n=== EVAL DONE\n');

%% ---------------- helpers ----------------
function [NE, ok] = baselineFrame(I)     % detectProbes_v1 per-frame maths, verbatim
    W=1920; H=1080; hfov=1.5708; fx=(W/2)/tan(hfov/2); fy=fx; cx=W/2; cy=H/2;
    scale=0.5; fxs=fx*scale; fys=fy*scale;
    intr = cameraIntrinsics([fxs fys],[cx*scale cy*scale],[H*scale W*scale]);
    imgS = imresize(I, scale); NE = zeros(0,2); ok = false;
    try, [ids,locs,poses] = readArucoMarker(imgS, "DICT_ARUCO_ORIGINAL", intr, 0.15); catch, ids = []; end
    k = find(ids==101, 1); if isempty(k), return; end
    ok = true; h = poses(k).Translation(3); cM = mean(locs(:,:,k), 1);
    c = (detectProbePixelsColour(I) + 0.5) / 2;           % same detector, back in half-res pixels
    for i = 1:size(c,1)
        du = c(i,1)-cM(1); dv = c(i,2)-cM(2); hEff = h - 0.10;
        NE(end+1,:) = [dv*hEff/fys, du*hEff/fxs]; %#ok<AGROW>   % mN = camY, mE = camX
    end
end

function probes = clusterV1(det)          % detectProbes_v1 clustering, verbatim
    thr = 0.25; probes = struct('N',{},'E',{},'n',{}); if isempty(det), return; end
    used = false(size(det,1),1);
    for i=1:size(det,1)
        if used(i), continue; end
        grp = hypot(det(:,1)-det(i,1), det(:,2)-det(i,2)) < thr & ~used; used(grp) = true;
        P = det(grp,:); probes(end+1) = struct('N',median(P(:,1)),'E',median(P(:,2)),'n',sum(grp)); %#ok<AGROW>
    end
end

function r = scoreIt(NE, segs, GT, gt, clusterFn)
    dmin = min(pd2(NE, GT), [], 2);
    r.nDet = size(NE,1); r.medErr = median(dmin); r.p90Err = pct90(dmin); r.nFalse = sum(dmin > 0.5);
    r.segNames = unique(segs);
    for s = 1:numel(r.segNames)
        inSeg = strcmp(segs, r.segNames{s});
        r.segMed(s) = median(dmin(inSeg & dmin <= 0.5)); r.segN(s) = sum(inSeg & dmin <= 0.5); r.segFar(s) = sum(inSeg & dmin > 0.5);
    end
    P = clusterFn(NE); r.P = P; C = [[P.N]' [P.E]'];
    r.probeErr = nan(1, numel(gt)); r.probeSector = repmat({''}, 1, numel(gt)); used = false(numel(P), 1);
    for i = 1:numel(gt)
        if isempty(C), break; end
        d = hypot(C(:,1)-GT(i,1), C(:,2)-GT(i,2)); d(used) = inf; [dm, j] = min(d);
        if dm <= 0.5, r.probeErr(i) = dm; used(j) = true; r.probeSector{i} = probeSector(C(j,2), C(j,1)); end
    end
    r.nFound = sum(~isnan(r.probeErr)); r.nMissed = numel(gt) - r.nFound; r.nExtra = sum(~used); r.extra = P(~used);
end

function gt = readGroundTruth(file)
    txt = fileread(file);
    tok = regexp(txt, 'Name: (probe_\d+)\s*\n[^\n]*\n\s*\[([^\]]+)\]\s*\n\s*\[([^\]]+)\]', 'tokens');
    gt = struct('name', {}, 'N', {}, 'E', {});
    for i = 1:numel(tok)
        xyz = sscanf(tok{i}{2}, '%f')'; rpy = sscanf(tok{i}{3}, '%f')';
        cr=cos(rpy(1)); sr=sin(rpy(1)); cp=cos(rpy(2)); sp=sin(rpy(2)); cy=cos(rpy(3)); sy=sin(rpy(3));
        Rm = [cy -sy 0; sy cy 0; 0 0 1] * [cp 0 sp; 0 1 0; -sp 0 cp] * [1 0 0; 0 cr -sr; 0 sr cr];
        c = xyz' + Rm * [0; 0; -0.097];        % top-view visual centre of tip + shaft + handle
        gt(end+1) = struct('name', tok{i}{1}, 'N', c(2), 'E', c(1)); %#ok<AGROW>
    end
end

function c = corr1(a, b)
    a = a - mean(a); b = b - mean(b); c = sum(a.*b) / sqrt(sum(a.^2) * sum(b.^2));
end

function D = pd2(A, B)
    D = sqrt(max(sum(A.^2, 2) + sum(B.^2, 2)' - 2*(A*B'), 0));
end

function v = pct90(x)
    x = sort(x(:)); if isempty(x), v = NaN; return; end
    v = x(max(1, ceil(0.9*numel(x))));
end
