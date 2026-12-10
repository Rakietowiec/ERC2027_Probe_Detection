function [NE, info] = locateProbesInFrame(I, K, opts)
%LOCATEPROBESINFRAME Probe positions in one frame, in metres relative to the ArUco marker.
%   [NE, info] = locateProbesInFrame(I, K) returns an Nx2 matrix [North East] for every
%   probe seen in image I. K is the 3x3 camera matrix as published on camera_info
%   (ROS convention, 0-based principal point).
%
%   How it works: the full 6-DoF pose of the marker is estimated from its four corners.
%   Each probe pixel is turned into a viewing ray and intersected with the marker's
%   ground plane. Because everything happens in the marker's own frame, drone yaw,
%   roll, pitch and altitude are all handled automatically - no telemetry needed.
%
%   opts (all optional): markerId (101), markerSize (0.15 m), dict ("DICT_ARUCO_ORIGINAL"),
%   probeHeight (0.005 m above the marker plane), detector (@detectProbePixelsColour:
%   any function that takes a full-res RGB image and returns Nx2 pixel centres).
%   geometry: "level" (default) - height and yaw from the marker, camera assumed to look
%             straight down. Robust: a 15 cm marker seen from 3-5 m gives a reliable yaw
%             but a noisy tilt, and tilt errors of a few degrees move points by tens of cm.
%             "pose" - full 6-DoF marker pose including tilt. Exact when the marker is big
%             in the image; worse in practice for small/far markers.
%   The marker frame is assumed to have x = East, y = North (true in the ERC sim world).
    if nargin < 3, opts = struct(); end
    markerId    = getOpt(opts, 'markerId', 101);
    markerSize  = getOpt(opts, 'markerSize', 0.15);
    dict        = getOpt(opts, 'dict', "DICT_ARUCO_ORIGINAL");
    probeHeight = getOpt(opts, 'probeHeight', 0.005);
    detector    = getOpt(opts, 'detector', @detectProbePixelsColour);
    geometry    = getOpt(opts, 'geometry', "level");

    [H, W, ~] = size(I);
    NE = zeros(0, 2);
    info = struct('markerFound', false, 'markerRes', "", 'pixels', zeros(0, 2), 'tiltDeg', NaN, 'heightM', NaN);

    % --- marker pose: full resolution first, half resolution as fallback ---
    intr = cameraIntrinsics([K(1,1) K(2,2)], [K(1,3) K(2,3)] + 1, [H W]);   % ROS 0-based -> MATLAB 1-based
    T = findMarker(I, dict, intr, markerSize, markerId);
    if ~isempty(T)
        info.markerRes = "full";
    else
        Is = imresize(I, 0.5);
        intrS = cameraIntrinsics([K(1,1) K(2,2)] / 2, ([K(1,3) K(2,3)] + 0.5) / 2 + 0.5, [size(Is,1) size(Is,2)]);
        T = findMarker(Is, dict, intrS, markerSize, markerId);
        if ~isempty(T), info.markerRes = "half"; end
    end
    if isempty(T), return; end
    info.markerFound = true;

    % --- probe pixels -> rays -> intersection with the marker plane ---
    px = detector(I);
    info.pixels = px;
    if isempty(px), return; end
    R = T.R; t = T.Translation(:);
    info.tiltDeg = acosd(min(1, abs(R(3,3))));               % camera axis vs marker normal
    info.heightM = t(3);
    rays = [(px(:,1)' - intr.PrincipalPoint(1)) / intr.FocalLength(1);
            (px(:,2)' - intr.PrincipalPoint(2)) / intr.FocalLength(2);
            ones(1, size(px, 1))];                            % camera-frame rays, z = 1
    if geometry == "pose"
        camInMarker = -R' * t;                                % camera centre in marker frame
        z0 = probeHeight * sign(camInMarker(3));
        raysM = R' * rays;
        lam = (z0 - camInMarker(3)) ./ raysM(3, :);
        P = camInMarker + lam .* raysM;                       % 3xN points in marker frame
        keep = lam > 0;
        NE = [P(2, keep)' P(1, keep)'];                       % marker y = North, x = East
    else
        Pc = rays * (t(3) - probeHeight);                     % ground points, camera frame
        dxy = Pc(1:2, :) - t(1:2);                            % offset from marker centre
        ex = R(1:2, 1) / norm(R(1:2, 1));                     % marker x axis seen from above
        ey = R(1:2, 2) / norm(R(1:2, 2));                     % marker y axis seen from above
        NE = [(ey' * dxy)' (ex' * dxy)'];
    end
end

function T = findMarker(I, dict, intr, markerSize, markerId)
    T = [];
    try
        [ids, ~, poses] = readArucoMarker(I, dict, intr, markerSize);
    catch
        return
    end
    k = find(ids == markerId, 1);
    if ~isempty(k), T = poses(k); end
end

function v = getOpt(s, name, default)
    if isfield(s, name), v = s.(name); else, v = default; end
end
