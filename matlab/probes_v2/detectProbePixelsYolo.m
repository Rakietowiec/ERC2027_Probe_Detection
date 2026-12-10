function [centers, corners, scores] = detectProbePixelsYolo(I, opts)
%DETECTPROBEPIXELSYOLO Probe pixel centres from the YOLO-OBB detector (ONNX).
%   Same interface as detectProbePixelsColour: full-resolution RGB image in, Nx2 pixel centres out
%   (full-resolution MATLAB pixel coordinates, pixel centres at integers). Use it in locateProbesInFrame
%   with opts.detector = @detectProbePixelsYolo.
%
%   [centers, corners, scores] = detectProbePixelsYolo(I, opts)
%     corners  Nx8 rotated box corners [x1 y1 ... x4 y4], same coordinates
%     scores   Nx1 confidence
%   opts (all optional):
%     model      path to the .onnx file (default: models/probe_obb_v2_480x640.onnx in the repo)
%     inputSize  [height width] of the model input (default [480 640], as exported)
%     conf       confidence threshold (0.25, as in evaluation)
%     maxDet     at most this many detections per image (5)
%     workWidth  resize the image to this width first, with antialiasing (507 = width of the drone-stream photos
%                the model was trained on). This only matches their sharpness: the marker's size in the network
%                input is 640/(image width) either way, because the letterbox rescales to 640. [] = no resize.
%                (Check, 6 Dec 2026: in the sim, [] gave one false positive that 507 did not.)
%   Scale limit: the model was trained on photos taken 0.5-2.5 m above the ground (marker ~20-48 px long at 507 px
%   width). At mission altitude the marker is smaller, and recall drops (test photos shrunk to 0.5 / 0.4 of
%   their size: 69 / 41 % found, dataset_tools/scale_test.py). See results/detector_v2/TEST.md.
%
%   Model: YOLO26n-OBB trained on real drone-stream photos of the golden marker (detector v2, Dec 2026,
%   results/detector_v2). Preprocessing copies Ultralytics: letterbox to the model input (bilinear resize, grey 114
%   padding, centred), RGB scaled to [0,1]. The default 480x640 input is the geometry the model was evaluated at
%   (Ultralytics turns a 507x380 photo into 640x480); the earlier 640x640 export (used before 6 Dec 2026)
%   changed results on a few hard photos. For images that are not 4:3 the grey bands differ from Ultralytics, which
%   pads only to a multiple of 32. Needs the "Deep Learning Toolbox Converter for ONNX Model Format" add-on. The network is loaded once and kept between calls.
    if nargin < 2, opts = struct(); end
    here = fileparts(mfilename('fullpath'));
    model     = getOpt(opts, 'model', fullfile(here, '..', '..', 'models', 'probe_obb_v2_480x640.onnx'));
    inSize    = getOpt(opts, 'inputSize', [480 640]);
    confThr   = getOpt(opts, 'conf', 0.25);
    maxDet    = getOpt(opts, 'maxDet', 5);
    if isfield(opts, 'workWidth'), workWidth = opts.workWidth; else, workWidth = 507; end   % [] must stay [] (no resize)

    persistent net netFile
    if isempty(net) || ~strcmp(netFile, model)
        net = importNetworkFromONNX(model); netFile = model;
    end

    if isfloat(I) && max(I(:)) <= 1, I = uint8(255 * I); elseif ~isa(I, 'uint8'), I = im2uint8(I); end   % double [0,1] or uint16 input
    if size(I, 3) == 1, I = repmat(I, 1, 1, 3); end                                                  % greyscale -> RGB
    img = I; s0 = 1;
    if ~isempty(workWidth) && size(I, 2) ~= workWidth
        s0 = workWidth / size(I, 2);
        img = imresize(I, s0, 'bilinear', 'Antialiasing', true);
    end
    [h, w, ~] = size(img);
    Hn = inSize(1); Wn = inSize(2); r = min(Hn / h, Wn / w);
    nw = round(w * r); nh = round(h * r);
    dw = (Wn - nw) / 2; dh = (Hn - nh) / 2;
    top = round(dh - 0.1); left = round(dw - 0.1);
    lb = uint8(114 * ones(Hn, Wn, 3));
    lb(top + (1:nh), left + (1:nw), :) = imresize(img, [nh nw], 'bilinear', 'Antialiasing', false);

    Y = predict(net, dlarray(single(lb) / 255, 'SSC'));
    Y = squeeze(double(extractdata(Y)));
    if size(Y, 1) ~= 6, Y = Y.'; end                  % rows: cx cy w h conf angle (letterbox pixels, radians)

    keep = find(Y(5, :) >= confThr);
    [~, order] = sort(Y(5, keep), 'descend'); keep = keep(order);
    sel = [];
    for k = keep                                        % greedy suppression of overlapping candidates
        if numel(sel) >= maxDet, break; end
        if isempty(sel) || all(hypot(Y(1, sel) - Y(1, k), Y(2, sel) - Y(2, k)) > 0.5 * max(Y(3:4, k)))
            sel(end + 1) = k; %#ok<AGROW>
        end
    end

    n = numel(sel); centers = zeros(n, 2); corners = zeros(n, 8); scores = zeros(n, 1);
    for i = 1:n
        y = Y(:, sel(i));
        toImg = @(px, py) [((px - left) / r) / s0 + 0.5, ((py - top) / r) / s0 + 0.5];   % +0.5: MATLAB pixel centres
        centers(i, :) = toImg(y(1), y(2));
        c = cos(y(6)); s = sin(y(6));
        dx = [1 -1 -1 1] * y(3) / 2; dy = [1 1 -1 -1] * y(4) / 2;
        px = y(1) + dx * c - dy * s; py = y(2) + dx * s + dy * c;
        p = toImg(px(:), py(:)); corners(i, :) = reshape(p.', 1, []);
        scores(i) = y(5);
    end
end

function v = getOpt(s, name, default)
    if isfield(s, name) && ~isempty(s.(name)), v = s.(name); else, v = default; end
end
