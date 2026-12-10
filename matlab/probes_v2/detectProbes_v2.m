function [probes, flight] = detectProbes_v2(opts)
%DETECTPROBES_V2 Fly the scan pattern and report probe positions relative to marker 101.
%   probes = detectProbes_v2() flies the same pattern as detectProbes_v1 (3.5 m, sweeps
%   at E = 0, +1.5, -1.5, 0) and returns a struct array with N, E (metres from the marker),
%   n (supporting detections) and sector.
%
%   Differences from v1:
%     - geometry from the marker (locateProbesInFrame): height + yaw from marker 101,
%       camera assumed level. Correct under any drone yaw, no sign tuning.
%       Sim-verified: median error 3.7 cm, 90% of detections within 6.5 cm
%     - camera matrix read from /rgb_camera/camera_info instead of hard-coded
%     - robust clustering (clusterProbes): one cluster per probe, one-off detections dropped
%     - switches to offboard explicitly and checks it before arming (v1's set_mode
%       could silently fail, leaving the drone on the ground)
%     - a probe is reported only if seen from at least minWaypoints (2) waypoints, and the
%       frames at one waypoint are at least minFrameGap (0.3 s, camera time) apart, so that
%       neither one hover nor near-identical consecutive frames count as several views
%       (separate check of the clean re-flights, 6 Dec 2026)
%   opts: scanAlt (3.5), waypointsE ([0 1.5 -1.5 0]), framesPerWaypoint (3), saveDir (''),
%         detector (@detectProbePixelsYolo = detector v2, the default since 7 Dec 2026; @detectProbePixelsColour
%         for last year's colour detector),
%         minWaypoints (2), minFrameGap (0.3 s), altTol (0.5 m)
%   flight (second output): per waypoint, the flight mode and height (from telemetry) before and after its frames,
%   and offPlan = true where the drone was not in Offboard or more than altTol from scanAlt. Such waypoints are
%   printed as WARNING lines: PX4 can drop out of Offboard into a failsafe (RTL) mid-mission while the go-to
%   commands still report success (sim, 7 Dec 2026), and then the scan covers less than planned.
%   A WARNING is also printed when PX4 left Offboard at any time during the scan, even briefly.
    if nargin < 1, opts = struct(); end
    scanAlt = getOpt(opts, 'scanAlt', 3.5);
    wpE     = getOpt(opts, 'waypointsE', [0 1.5 -1.5 0]);
    nFrames = getOpt(opts, 'framesPerWaypoint', 3);
    saveDir = getOpt(opts, 'saveDir', '');
    detector = getOpt(opts, 'detector', @detectProbePixelsYolo);
    minWp   = getOpt(opts, 'minWaypoints', 2);
    minGap  = getOpt(opts, 'minFrameGap', 0.3);
    altTol  = getOpt(opts, 'altTol', 0.5);
    fprintf('detector: %s\n', func2str(detector));
    if ~isempty(saveDir) && ~exist(saveDir, 'dir'), mkdir(saveDir); end
    maxNumCompThreads(4);
    setenv('ROS_DOMAIN_ID', '0');

    d = DroneControllerMATLAB(); pause(2);
    infoSub = ros2subscriber(d.Node, "/rgb_camera/camera_info", "sensor_msgs/CameraInfo", "Reliability", "besteffort");
    ci = receive(infoSub, 30); clear infoSub
    K = reshape(double(ci.k), 3, 3)';
    t0 = tic; detector(zeros(double(ci.height), double(ci.width), 3, 'uint8'));   % load the detector (YOLO network) on the ground
    fprintf('detector ready (%.1f s)\n', toc(t0));

    enterOffboard(d);
    d.sendAndWait(d.ArmClient, ros2message(d.ArmClient), 'Arm');
    d.takeoff(scanAlt);
    modeWatch('', true);   % count every drop out of Offboard from here to landing (PX4 can fall back for under a second)
    watchSub = ros2subscriber(d.Node, d.NS + "/telemetry", "drone_interfaces/Telemetry", ...
                              @(m) modeWatch(char(m.flight_mode)), "Reliability", "besteffort");

    NE = zeros(0, 2); WP = zeros(0, 1); nSeen = 0; nUsed = 0; nRepeat = 0; prevE = 0; used = {};
    flight = struct('wp', {}, 'E', {}, 'modeBefore', {}, 'altBefore', {}, 'modeAfter', {}, 'altAfter', {}, 'offPlan', {});
    for wp = 1:numel(wpE)
        d.goto_relative(0, wpE(wp) - prevE, 0); prevE = wpE(wp);
        pause(1.5);
        fb = flightState(d);
        % Subscribe only while taking this waypoint's frames: with large DDS buffers every 1920x1080 frame arrives
        % (~25/s, ~150 MB/s), and a permanent subscription overloads the laptop (PX4 dropped out, 6 Dec 2026).
        imgSub = ros2subscriber(d.Node, "/rgb_camera/image", "sensor_msgs/Image", "Reliability", "besteffort", "Depth", 1);
        imgs = {}; lastStamp = -inf;
        for f = 1:nFrames                % grab first, process after unsubscribing
            pause(0.4);
            % A new image that arrives after this point, never the same image twice (6 Dec 2026, separate sim check),
            % and at least minGap seconds of camera time after the previous frame kept at this waypoint.
            m = []; tWait = tic;
            while toc(tWait) < 5
                try, mm = receive(imgSub, 5); catch, break; end
                st = double(mm.header.stamp.sec) + 1e-9 * double(mm.header.stamp.nanosec);
                if st - lastStamp >= minGap, m = mm; lastStamp = st; break; end
            end
            if isempty(m), fprintf('waypoint %d frame %d: no new image within 5 s\n', wp, f); continue; end
            I = rosReadImage(m);
            if any(cellfun(@(J) isequal(J, I), used)), nRepeat = nRepeat + 1; fprintf('waypoint %d frame %d: repeated image, skipped\n', wp, f); continue; end
            used{end + 1} = I; imgs(end + 1, :) = {f, I}; %#ok<AGROW>
            fprintf('waypoint %d frame %d: image stamp %d.%09d\n', wp, f, m.header.stamp.sec, m.header.stamp.nanosec);
        end
        clear imgSub
        fa = flightState(d);
        bad = @(st) ~strcmp(st.mode, 'Offboard') || ~(abs(st.alt - scanAlt) <= altTol);
        flight(end + 1) = struct('wp', wp, 'E', wpE(wp), 'modeBefore', fb.mode, 'altBefore', fb.alt, ...
                                 'modeAfter', fa.mode, 'altAfter', fa.alt, 'offPlan', bad(fb) || bad(fa)); %#ok<AGROW>
        if flight(end).offPlan
            fprintf('WARNING waypoint %d (E %+.1f m): mode %s / %s, height %.2f / %.2f m (planned Offboard, %.1f +- %.1f m)\n', ...
                    wp, wpE(wp), fb.mode, fa.mode, fb.alt, fa.alt, scanAlt, altTol);
        end
        for k = 1:size(imgs, 1)
            [f, I] = imgs{k, :}; nSeen = nSeen + 1;
            if ~isempty(saveDir), imwrite(I, fullfile(saveDir, sprintf('v2_%02d_%d.png', wp, f))); end
            [ne, info] = locateProbesInFrame(I, K, struct('detector', detector));
            if info.markerFound, nUsed = nUsed + 1; NE = [NE; ne]; WP = [WP; wp * ones(size(ne, 1), 1)]; end %#ok<AGROW>
        end
    end
    [nDrops, dropModes] = modeWatch(); clear watchSub
    landNow(d);

    probes = clusterProbes(NE, [], [], WP, minWp);
    fprintf('frames: %d distinct (%d repeats skipped), with marker: %d, detections: %d\n', nSeen, nRepeat, nUsed, size(NE, 1));
    if nDrops > 0
        fprintf('WARNING: PX4 left Offboard %d time(s) during the scan (%s); check the probe count\n', nDrops, strjoin(dropModes, ', '));
    end
    if any([flight.offPlan])
        fprintf('WARNING: %d of %d waypoints flown off plan (not Offboard, or wrong height): the scan may have missed probes\n', ...
                nnz([flight.offPlan]), numel(flight));
    end
    for i = 1:numel(probes)
        probes(i).sector = probeSector(probes(i).E, probes(i).N);
        fprintf('probe %d: N=%+.2f E=%+.2f -> %s  (%d detections, %d waypoints)\n', i, probes(i).N, probes(i).E, probes(i).sector, probes(i).n, probes(i).nGroups);
    end
    d.stop();
end

function enterOffboard(d)
    waitForServer(d.ModeClient, 'Timeout', 10);
    req = ros2message(d.ModeClient); req.mode = 'GUIDED';
    for a = 1:4
        try, call(d.ModeClient, req, 'Timeout', 5); catch, end
        pause(1.5);
        if strcmp(d.Telemetry.flight_mode, 'Offboard'), return; end
    end
    error('detectProbes_v2:offboard', 'Could not switch to offboard (mode: %s)', d.Telemetry.flight_mode);
end

function [n, modes] = modeWatch(mode, reset)
    % telemetry callback: counts changes from Offboard to any other mode
    persistent N M last
    if nargin > 1 && reset, N = 0; M = {}; last = 'Offboard'; return; end
    if nargin > 0 && ~isempty(mode)
        if strcmp(last, 'Offboard') && ~strcmp(mode, 'Offboard'), N = N + 1; M = union(M, {mode}); end
        last = mode;
    end
    n = N; modes = M;
end

function st = flightState(d)
    st = struct('mode', char(d.Telemetry.flight_mode), 'alt', double(d.Telemetry.alt));
    if isempty(st.mode), st.mode = '?'; end
end

function landNow(d)
    req = ros2message(d.ModeClient); req.mode = 'LAND';
    try, call(d.ModeClient, req, 'Timeout', 5); catch, end
    for k = 1:40, pause(1); if d.Telemetry.alt < 0.4, break; end, end
end

function v = getOpt(s, name, default)
    if isfield(s, name), v = s.(name); else, v = default; end
end
