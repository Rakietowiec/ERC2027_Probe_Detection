% record_flyover.m - fly a fixed pattern in the ERC sim and save every frame
% with telemetry, so detection/geometry variants can be scored offline on
% identical data.  Output: data/flyover_<date_time>/{f###.png, meta.mat, gz_poses.txt}
% (a new folder each run, so the committed data/flyover1 is never overwritten;
%  override with KNR_FLYOVER_OUT). Score it with: KNR_FLYOVER=<that folder> eval_flyover
here   = fileparts(mfilename('fullpath'));
repo   = fileparts(fileparts(fileparts(here)));
outdir = getenv('KNR_FLYOVER_OUT');
if isempty(outdir), outdir = fullfile(repo, 'data', ['flyover_' char(datetime('now', 'Format', 'yyyyMMdd_HHmm'))]); end
if ~exist(outdir, 'dir'), mkdir(outdir); end
fprintf('recording to %s\n', outdir);

d = DroneControllerMATLAB(); pause(3);
imgSub  = ros2subscriber(d.Node, "/rgb_camera/image", "sensor_msgs/Image", "Reliability", "besteffort", "Depth", 1);
infoSub = ros2subscriber(d.Node, "/rgb_camera/camera_info", "sensor_msgs/CameraInfo", "Reliability", "besteffort");
K = []; Dist = [];
try
    ci = receive(infoSub, 10); K = reshape(double(ci.k), 3, 3)'; Dist = double(ci.d(:))';
    fprintf('camera_info: %dx%d fx=%.2f fy=%.2f cx=%.2f cy=%.2f dist=%s\n', ci.width, ci.height, K(1,1), K(2,2), K(1,3), K(2,3), mat2str(Dist, 3));
catch e, fprintf('camera_info FAIL: %s\n', e.message); end

% --- offboard (explicit, verified) + arm + takeoff ---
waitForServer(d.ModeClient, 'Timeout', 10);
req = ros2message(d.ModeClient); req.mode = 'GUIDED';
for a = 1:4
    try, call(d.ModeClient, req, 'Timeout', 5); catch, end
    pause(1.5); if strcmp(d.Telemetry.flight_mode, 'Offboard'), break; end
end
fprintf('mode: %s\n', d.Telemetry.flight_mode);
if ~strcmp(d.Telemetry.flight_mode, 'Offboard'), error('not in offboard'); end
d.sendAndWait(d.ArmClient, ros2message(d.ArmClient), 'Arm');
d.takeoff(3.5);

frames = struct('file', {}, 'seg', {}, 'tel', {}, 'stamp', {});
N_PER = 3;
% plan rows: segment, action, args   (goto_relative: north, east, down)
plan = {
  'A_3.5m_yaw0', 'none',  [];
  'A_3.5m_yaw0', 'goto',  [0  1.5 0];
  'A_3.5m_yaw0', 'goto',  [0 -3.0 0];
  'A_3.5m_yaw0', 'goto',  [0  1.5 0];
  'B_5m_yaw0',   'goto',  [0  0 -1.5];
  'B_5m_yaw0',   'goto',  [1  0  0];
  'B_5m_yaw0',   'goto',  [-2 0  0];
  'B_5m_yaw0',   'goto',  [1  0  1.5];   % back to centre, 3.5 m
  'C_3.5m_yaw45','yaw',   pi/4;
  'C_3.5m_yaw45','goto',  [0  1.5 0];
  'C_3.5m_yaw45','goto',  [0 -3.0 0];
  'C_3.5m_yaw45','goto',  [0  1.5 0];
};
for p = 1:size(plan, 1)
    seg = plan{p,1}; act = plan{p,2}; arg = plan{p,3};
    switch act
        case 'goto', d.goto_relative(arg(1), arg(2), arg(3));
        case 'yaw',  d.set_yaw(arg, true);
    end
    pause(2.5);
    for k = 1:N_PER
        pause(0.6);
        m = imgSub.LatestMessage;
        if isempty(m), continue; end
        I = rosReadImage(m);
        fn = sprintf('f%03d.png', numel(frames) + 1);
        imwrite(I, fullfile(outdir, fn));
        frames(end+1) = struct('file', fn, 'seg', seg, 'tel', d.Telemetry, ...
                               'stamp', double(m.header.stamp.sec) + 1e-9*double(m.header.stamp.nanosec)); %#ok<SAGROW>
        fprintf('%s %s alt=%.2f yaw=%.1fdeg\n', fn, seg, d.Telemetry.alt, rad2deg(d.Telemetry.yaw));
    end
end
save(fullfile(outdir, 'meta.mat'), 'frames', 'K', 'Dist');
% true probe poses straight from Gazebo (needs docker access, i.e. run inside WSL)
[st, gz] = system(['docker exec knr_drone_px4 bash -c ''export GZ_CONFIG_PATH=/usr/share/gz; ' ...
    'for p in probe_1 probe_2 probe_3 aruco_liftoff; do echo "## $p"; gz model -m $p -p 2>&1 | grep -v Warning; done''']);
if st == 0, fid = fopen(fullfile(outdir, 'gz_poses.txt'), 'w'); fwrite(fid, gz); fclose(fid);
else, warning('could not read Gazebo poses: %s', gz); end
fprintf('saved %d frames\n', numel(frames));

req.mode = 'LAND'; try, call(d.ModeClient, req, 'Timeout', 5); catch, end
for k = 1:40, pause(1); if d.Telemetry.alt < 0.4, break; end, end
fprintf('=== RECORD DONE, alt=%.2f\n', d.Telemetry.alt);
d.stop();
