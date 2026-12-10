# data/

## flyover1/
Sim flyover recorded on 25 Nov 2026 with `matlab/probes_v2/eval/record_flyover.m`
(ERC_test world, x500_mono_cam_down, camera 1920x1080, fx = fy = 960, no distortion).

- `f001.png` ... `f036.png`: camera frames, 3 per waypoint
  - `A_3.5m_yaw0` (f001-f012): 3.5 m, heading ~96 deg, east offsets 0 / +1.5 / -1.5 / 0 m
  - `B_5m_yaw0` (f013-f024): 5 m, north offsets 0 / +1 / -1 m, then back down to 3.5 m
  - `C_3.5m_yaw45` (f025-f036): 3.5 m after a +45 deg yaw, same east sweep as A
- `meta.mat`: `frames` (file, segment, telemetry, timestamp) and `K` / `Dist` from camera_info
- `gz_poses.txt`: true probe and marker poses read from Gazebo after the flight (ground truth)

New recordings go to `data/flyover_<date_time>/` (`matlab/probes_v2/eval/record_flyover.m`, with the sim running).
