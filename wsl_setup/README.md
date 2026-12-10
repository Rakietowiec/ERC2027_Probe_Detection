# wsl_setup/ - setup and run scripts for Windows + WSL

For the probe detector use `../probe.sh` (data, training, evaluation, MATLAB check) and `../sim.sh` (sim tests); guide: `../README.md`. They call the scripts below where needed.

Scripts for the whole stack inside WSL 2 (Ubuntu 24.04): sim, MATLAB, CVAT and the YOLO environment (training itself: `../probe.sh train`).
The step-by-step guide they follow is [`docs/setup_wsl.md`](../docs/setup_wsl.md).

- Run them from an Ubuntu terminal, e.g. `bash ~/ERC2027_Probe_Detection/wsl_setup/14_cvat.sh`
  (the ones marked *root* with `sudo bash ...`).
- Most scripts log to `~/knr_logs/` (set `KNR_LOG_DIR=/some/folder` to change); 10-13 log to `results/` in the repo, 07 writes no log.
- MATLAB is found on `PATH`, else in `~/MATLAB/R2026a/bin` or `~/bin` (set `MATLAB=/path/to/matlab` to override).
- `windows/`: double-click shortcuts for Windows (CVAT start/stop/login, WSL MATLAB, stop everything).
- `wslconfig.example`: copy to `C:\Users\<you>\.wslconfig`, then `wsl --shutdown` in PowerShell.

## One-time setup (in order)
| Script | What it does |
|---|---|
| `02_docker.sh` (root) | Docker + NVIDIA container toolkit, adds you to the docker group |
| `03_repo_container.sh` | Clone/update this repo, create the `knr_drone_px4` sim container (WSL GPU flags), PX4 deps |
| `04_host_prereqs.sh` (root) | gcc-12, Python 3.10, QGroundControl + MATLAB runtime libraries |
| `05_px4_build.sh` | QGroundControl AppImage + `make px4_sitl` |
| `06_matlab_install.sh` | Unzip the MATLAB Linux installer from Windows Downloads and run it |
| `07_matlab_prep.sh` | Copy message packages, Fast DDS UDP profile, `startup.m` |
| `08_genmsg.sh` + `build_msgs.m` | `ros2genmsg` for px4_msgs + drone_interfaces (30-60 min, memory heavy) |
| `14_cvat.sh` | CVAT (latest stable release) into `~/cvat`, started at http://localhost:8080 |
| `14b_cvat_user.sh` | Create your CVAT admin login (you type username, email + password) |
| `cvat_no_autostart.sh` | For CVAT installed before 5 Dec 2026: stop it auto-starting with WSL (14_cvat.sh now does this) |
| `15_yolo_env.sh` | `~/yolo-venv`: Ultralytics + CUDA PyTorch + ONNX for YOLO-OBB training |
| `16_yolo_test.sh` | 3-epoch GPU smoke test on a tiny sample dataset + ONNX export |
| `17_matlab_onnx_check.sh` + `onnx_check.m` | MATLAB loads and runs the exported ONNX model (needs the ONNX converter add-on) |

## Every session
| Script | What it does |
|---|---|
| `T1_sim.sh` | PX4 SITL + Gazebo (ERC_test) + camera bridge |
| `T2_agent.sh` | MicroXRCE-DDS agent (waits for PX4) |
| `T3_handler.sh` | drone_handler_px4 (waits for the agent) |
| `T4_qgc.sh` | QGroundControl (PX4 needs its heartbeat to arm) |
| `status.sh` | What's running + latest log lines |
| `stop_sim.sh` | Kill everything (Gazebo leaks ~65 MB/min in WSL: restart every ~45 min) |
| `check_ros.sh` | Topics, actions, odometry, camera rate, real-time factor |

CVAT: `cd ~/cvat && docker compose stop` / `docker compose start` (or the `knr-cvat-stop` / `knr-cvat-start` aliases).

## Tests and probe work
The probe tests in the sim run from `../sim.sh` (`check`, `offline`, `start`, `live`, `stop`; see `README.md`).

