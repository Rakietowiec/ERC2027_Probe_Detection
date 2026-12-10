# ERC drone sim + probe detector: team setup on Windows (WSL)

Everything runs inside **WSL 2 (Ubuntu 24.04)** on Windows: the Gazebo/PX4 sim, MATLAB R2026a, CVAT for labelling the probe photos, and YOLO-OBB training on the GPU. Follow the sections in order; most one-time steps also have a script in `wsl_setup/` of this repo that does the same thing. Two checkouts are used: this repo at `~/ERC2027_Probe_Detection` (probe detector, tests, these scripts) and the team's sim repo [KNR-PW/Dron_symulacja](https://github.com/KNR-PW/Dron_symulacja) at `~/Dron_symulacja` (PX4, Gazebo world, ROS 2 messages) (most of them log to `~/knr_logs/`).

Tested on an RTX 2050 laptop (16 GB RAM): sim + MATLAB flight on 25 Nov 2026; CVAT 2.84.0 and YOLO-OBB GPU training (Ultralytics 8.4.227, PyTorch 2.14.1, CUDA 13.0) on 5 Dec 2026.

**You need:** Windows 10 (2004+) or 11, about 80 GB free disk, 16 GB RAM (WSL gets 10 GB), an NVIDIA GPU for training (`./probe.sh train` needs one; building the dataset and evaluating work without), a MathWorks account with the WUT licence, and (only if the repo is made private) a GitHub account with access to it.

| Part | Sections | Needed for |
|---|---|---|
| WSL, Docker, repo | 1–3 | everything |
| Sim + MATLAB | 4–9 | flying the drone, the probe algorithm |
| CVAT | 10 | labelling photos |
| YOLO training | 11 | the probe detector |

What differs from native Linux: WSLg provides the display (`DISPLAY=:0`, no Xorg switch); the GPU reaches containers through `/dev/dxg` (never install a Linux NVIDIA driver or CUDA inside WSL, the Windows driver serves both); `.wslconfig` caps memory, and running out of it freezes the whole laptop.

## 1. Windows side (PowerShell, once)

```
wsl --install -d Ubuntu-24.04
```

Pick a Linux username and password when Ubuntu first opens. Then create `C:\Users\<you>\.wslconfig` (copy of `wsl_setup/wslconfig.example`):

```
[wsl2]
memory=10GB
swap=8GB

[experimental]
autoMemoryReclaim=gradual
```

`autoMemoryReclaim` makes WSL hand unused memory (its disk cache) back to Windows; without it a 16 GB laptop runs out of RAM and lags. Run `wsl --shutdown` and reopen Ubuntu. Keep the Windows NVIDIA driver up to date, and install Google Chrome on Windows (CVAT's supported browser).

## 2. Docker + GPU toolkit (Ubuntu terminal)

```
sudo apt-get update
sudo apt-get install -y ca-certificates curl git gh x11-xserver-utils gnupg
sudo install -m 0755 -d /etc/apt/keyrings
sudo curl -fsSL https://download.docker.com/linux/ubuntu/gpg -o /etc/apt/keyrings/docker.asc
sudo chmod a+r /etc/apt/keyrings/docker.asc
echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.asc] https://download.docker.com/linux/ubuntu $(. /etc/os-release && echo "${UBUNTU_CODENAME:-$VERSION_CODENAME}") stable" | sudo tee /etc/apt/sources.list.d/docker.list
curl -fsSL https://nvidia.github.io/libnvidia-container/gpgkey | sudo gpg --yes --dearmor -o /usr/share/keyrings/nvidia-container-toolkit-keyring.gpg
curl -s -L https://nvidia.github.io/libnvidia-container/stable/deb/nvidia-container-toolkit.list | sed 's#deb https://#deb [signed-by=/usr/share/keyrings/nvidia-container-toolkit-keyring.gpg] https://#g' | sudo tee /etc/apt/sources.list.d/nvidia-container-toolkit.list
sudo apt-get update
sudo apt-get install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin nvidia-container-toolkit
sudo usermod -aG docker $USER
sudo nvidia-ctk runtime configure --runtime=docker
sudo systemctl restart docker
```

Close the terminal and open a new one so the docker group applies, then check that containers can see the GPU:

```
docker run --rm --gpus all ubuntu nvidia-smi --query-gpu=name --format=csv,noheader
```

## 3. Repos + sim container

Both repos are public. Clone this one (probe detector, tests, setup scripts) and the team's sim repo (PX4, Gazebo, ROS 2; recursive, it has submodules):

```
git clone https://github.com/Rakietowiec/ERC2027_Probe_Detection.git ~/ERC2027_Probe_Detection
git clone --recursive https://github.com/KNR-PW/Dron_symulacja.git ~/Dron_symulacja
```

Only training or evaluating the detector, no sim? The first clone is enough; follow `README.md`.

Create the sim container (or run `bash ~/ERC2027_Probe_Detection/wsl_setup/03_repo_container.sh`, which does all of this):

```
docker pull dierust/knr_px4_sim:latest
docker run -dit --name knr_drone_px4 --network host --shm-size=1g \
  --gpus all -e NVIDIA_DRIVER_CAPABILITIES=all -e NVIDIA_VISIBLE_DEVICES=all \
  --device /dev/dxg -v /usr/lib/wsl:/usr/lib/wsl:ro \
  -e DISPLAY=$DISPLAY -v /tmp/.X11-unix:/tmp/.X11-unix:rw \
  -v $HOME/Dron_symulacja:/root/Dron_symulacja:rw \
  -v $HOME/Dron_symulacja/src:/root/ros_ws/src:rw \
  dierust/knr_px4_sim:latest
docker exec knr_drone_px4 git config --global --add safe.directory "*"
docker exec knr_drone_px4 bash -c 'echo "source ~/ros_ws/install/setup.bash 2>/dev/null" >> ~/.bashrc'
docker exec knr_drone_px4 bash -c 'echo "numpy==$(python3 -c "import numpy; print(numpy.__version__)")" > /root/pip-constraints.txt'
docker exec -e RUNS_IN_DOCKER=true -e DEBIAN_FRONTEND=noninteractive -e PIP_CONSTRAINT=/root/pip-constraints.txt knr_drone_px4 \
  bash -c 'cd /root/Dron_symulacja/KNR_Drone_PX4_Autopilot && bash Tools/setup/ubuntu.sh --no-nuttx'
docker commit knr_drone_px4 knr_px4_sim:fixed
```

Add the shortcuts to `~/.bashrc`:

```
cat >> ~/.bashrc << 'EOF'
# >>> KNR drone sim >>>
xhost +local: > /dev/null 2>&1
export PX4_DIR=/root/Dron_symulacja/KNR_Drone_PX4_Autopilot
alias knr-sim='bash ~/Dron_symulacja/scripts/WSL_scripts/run_px4_sim_erc.sh'
alias knr-agent='bash ~/Dron_symulacja/scripts/run_microxrce.sh'
alias knr-handler='docker exec -it knr_drone_px4 bash -c "source /opt/ros/jazzy/setup.bash && source ~/ros_ws/install/setup.bash && ros2 run drone_hardware drone_handler_px4"'
alias knr-shell='docker exec -it knr_drone_px4 bash'
alias knr-qgc='~/Dron_symulacja/scripts/start_sim/QGroundControl-x86_64.AppImage > /dev/null 2>&1 &'
alias knr-matlab='CC=/usr/bin/gcc-12 CXX=/usr/bin/g++-12 matlab'
alias knr-yolo='source ~/yolo-venv/bin/activate'
alias knr-cvat-start='cd ~/cvat && docker compose start; cd - > /dev/null'
alias knr-cvat-stop='cd ~/cvat && docker compose stop; cd - > /dev/null'
# <<< KNR drone sim <<<
EOF
source ~/.bashrc
```

## 4. Host packages for MATLAB, QGroundControl and Python

Script: `sudo bash ~/ERC2027_Probe_Detection/wsl_setup/04_host_prereqs.sh`

```
sudo apt-get install -y software-properties-common unzip gcc-12 g++-12 python3-dev libpython3-dev python3-numpy libfuse2 libxcb-xinerama0 libxkbcommon-x11-0 libxcb-cursor0
sudo add-apt-repository -y ppa:deadsnakes/ppa && sudo apt-get update
sudo apt-get install -y python3.10 python3.10-dev python3.10-venv
sudo apt-get install -y libasound2t64 libcairo-gobject2 libcups2t64 libgbm1 libgtk-3-0t64 libnss3 libodbc2 libsndfile1 libxcomposite1 libxcursor1 libxdamage1 libxft2 libxrandr2 libxt6t64 libxtst6 libxxf86vm1 libsecret-1-0 libxkbfile1 locales-all net-tools xdg-utils
```

Python 3.10 is used twice: MATLAB's message build needs it, and the YOLO environment (section 11) is built on it.

## 5. Build PX4 and get QGroundControl

Script: `bash ~/ERC2027_Probe_Detection/wsl_setup/05_px4_build.sh`

```
cd ~/Dron_symulacja/scripts/start_sim
wget https://d176tv9ibo4jno.cloudfront.net/latest/QGroundControl-x86_64.AppImage && chmod +x QGroundControl-x86_64.AppImage
docker exec knr_drone_px4 bash -lc "cd /root/Dron_symulacja/KNR_Drone_PX4_Autopilot && make px4_sitl j=8"
```

This builds about 1160 steps and finishes with no `FAILED` lines.

## 6. MATLAB R2026a inside WSL

Download the **Linux** installer zip from MathWorks into Windows Downloads, then (script: `bash ~/ERC2027_Probe_Detection/wsl_setup/06_matlab_install.sh`, finds the zip itself):

```
mkdir -p ~/matlab_installer && cd ~/matlab_installer
unzip -q /mnt/c/Users/<windows-user>/Downloads/matlab_R2026a_Linux.zip
./install
```

Install to `~/MATLAB/R2026a` and select **ROS Toolbox, Computer Vision Toolbox, Image Processing Toolbox and Deep Learning Toolbox**. After the first start, also add the support package **Deep Learning Toolbox Converter for ONNX Model Format** (Home → Add-Ons → search "ONNX"): it is what loads the trained YOLO model. Put MATLAB on your path, then open a new terminal and check with `which matlab`:

```
echo 'export PATH="$HOME/MATLAB/R2026a/bin:$PATH"' >> ~/.bashrc
```

## 7. MATLAB message types (once, 30–60 min)

Script: `bash ~/ERC2027_Probe_Detection/wsl_setup/07_matlab_prep.sh` then `bash ~/ERC2027_Probe_Detection/wsl_setup/08_genmsg.sh`

```
mkdir -p ~/matlab_msgs ~/matlab_interfaces ~/Documents/MATLAB
cp -r ~/Dron_symulacja/src/px4_msgs ~/matlab_msgs/
cp -r ~/Dron_symulacja/src/drone_interfaces ~/matlab_interfaces/
for pkg in ~/matlab_msgs/px4_msgs ~/matlab_interfaces/drone_interfaces; do for f in "$pkg"/msg/*.msg "$pkg"/srv/*.srv "$pkg"/action/*.action; do [ -f "$f" ] || continue; iconv -f UTF-8 -t ASCII//TRANSLIT "$f" -o "$f.tmp" && mv "$f.tmp" "$f"; done; done
cat > ~/fastdds_udp.xml << 'EOF'
<dds xmlns="http://www.eprosima.com/XMLSchemas/fastRTPS_Profiles">
  <profiles>
    <transport_descriptors><transport_descriptor><transport_id>udp_transport</transport_id><type>UDPv4</type><sendBufferSize>4194304</sendBufferSize><receiveBufferSize>4194304</receiveBufferSize></transport_descriptor></transport_descriptors>
    <participant profile_name="udp_participant" is_default_profile="true">
      <rtps><userTransports><transport_id>udp_transport</transport_id></userTransports><useBuiltinTransports>false</useBuiltinTransports></rtps>
    </participant>
  </profiles>
</dds>
EOF
cat > ~/Documents/MATLAB/startup.m << 'EOF'
home = getenv('HOME');
addpath(fullfile(home, 'matlab_msgs/matlab_msg_gen_R2026a/glnxa64/install/m'));
addpath(fullfile(home, 'matlab_interfaces/matlab_msg_gen_R2026a/glnxa64/install/m'));
addpath(fullfile(home, 'ERC2027_Probe_Detection/matlab'), '-end');
addpath(fullfile(home, 'ERC2027_Probe_Detection/matlab/probes_v2'), '-end');
setenv('FASTRTPS_DEFAULT_PROFILES_FILE', fullfile(home, 'fastdds_udp.xml'));
setenv('ROS_DOMAIN_ID', '0');
EOF
```

The two buffer sizes in `fastdds_udp.xml` matter: a 1920x1080 camera image is 6.2 MB (about 95 UDP datagrams), and with Linux's default 208 KB receive buffer MATLAB got only 0.3 images per second from the sim; with 4 MB (the most allowed without sudo) it gets about 25 per second (measured 6 Dec 2026).

Then build. Stop the sim, CVAT and everything else first, because this step uses all the memory WSL has:

```
CC=/usr/bin/gcc-12 CXX=/usr/bin/g++-12 matlab -batch "pyenv('Version','/usr/bin/python3.10'); ros2genmsg(fullfile(getenv('HOME'),'matlab_msgs')); ros2genmsg(fullfile(getenv('HOME'),'matlab_interfaces')); disp('=== BUILD DONE')"
```

It's done when you see `Build succeeded` twice, then `=== BUILD DONE`. If the laptop freezes, let it run: the build usually completes anyway. After a restart, check for `~/matlab_interfaces/matlab_msg_gen_R2026a/glnxa64/install/m` before rebuilding.

## 8. Start the sim (every session)

Four Ubuntu terminals, in this order:

1. `knr-sim`, then wait for **Ready for takeoff!**
2. `knr-agent`
3. `knr-handler`, then wait for **Vehicle is ready to be set into offboard mode**
4. `knr-qgc`. PX4 needs QGroundControl's heartbeat before it will arm.

The same four steps are scripts in `~/ERC2027_Probe_Detection/wsl_setup/` (`T1_sim.sh` … `T4_qgc.sh`; T2 and T3 wait for their prerequisites on their own, so you can start all four at once). `stop_sim.sh` kills everything and `status.sh` shows what's running. From Windows: `wsl -d Ubuntu-24.04 -e bash -lc "bash ~/ERC2027_Probe_Detection/wsl_setup/T1_sim.sh"`.

Gazebo leaks about 65 MB of memory per minute in WSL: restart the sim every ~45 minutes.

## 9. First flight and the probe mission from MATLAB

Run `knr-matlab`, then in MATLAB:

```
d = DroneControllerMATLAB(); pause(3)
waitForServer(d.ModeClient, 'Timeout', 10);
req = ros2message(d.ModeClient); req.mode = 'GUIDED';
call(d.ModeClient, req, 'Timeout', 5); pause(2)
disp(d.Telemetry.flight_mode)        % must print Offboard before you arm
d.arm(); d.takeoff(5)                % takeoff straight after arm
d.land(); d.stop()
```

The probe mission (takeoff, scan, land, report probe positions relative to marker 101 and their sectors):

```
p = detectProbes_v2();
```

How it works and how well: `~/ERC2027_Probe_Detection/matlab/probes_v2/README.md`. Full test with the sim: `./sim.sh live` (see `README.md`).

## 10. CVAT: label the probe photos

CVAT (Computer Vision Annotation Tool) runs in Docker inside WSL; you use it from Chrome on Windows.

**Install (once, several GB of images):**

```
bash ~/ERC2027_Probe_Detection/wsl_setup/14_cvat.sh        # latest CVAT release into ~/cvat, starts it on port 8080
bash ~/ERC2027_Probe_Detection/wsl_setup/14b_cvat_user.sh  # create your own admin login (asks for username, email + password)
```

Open **http://localhost:8080** in Chrome and log in. From Windows you can also double-click the shortcuts in `wsl_setup/windows/` (CVAT start, CVAT stop, CVAT create login, MATLAB (WSL), WSL stop all) instead of typing in Ubuntu.

**Project setup (team rules):**

1. **Projects → + → Create a new project**: name `ERC probes`, one label **`probe`**.
2. Organise new photo dumps first with `python3 ~/ERC2027_Probe_Detection/dataset_tools/organise_photos.py` (see `dataset_tools/README.md`): it names the sessions and assigns whole locations to train/val/test **inside each session**, so every lighting condition is in every split. Then make **one task per session folder** and upload that folder (no-marker photos included).
3. Open the job. Draw a **rectangle** tight around the probe, then rotate it with the rotation handle so it follows the probe's long axis. Box the rod; the thin shadow directly under it may be included so the whole probe edge is covered, but not the long shadow it casts. One box per photo where the probe is visible. Photos from no-marker (`brak`) clips stay empty. A photo from a marker clip where you can't see the marker: leave it empty **and add it to `data/probe_photos/exclude_from_training.csv`**, otherwise it would teach "no marker" on a photo that has one.
4. Mark the job **completed** when it's done.

**Export:** Task → **Export annotations** → format **Ultralytics YOLO Oriented Bounding Boxes 1.0**. Don't use "Ultralytics YOLO Detection": it drops rotated boxes. Copy the label files into `data/probe_photos/labels/<session folder>/` in the repo; `dataset_tools/build_yolo_dataset.py` builds the train/val/test sets from there and from `manifest.csv`.

**Working as a group:** each person's CVAT is separate. Split the photo sessions between you, label your own sessions, and put each session's label files into `data/probe_photos/labels/<session folder>/` (one person commits them). To hand over a whole project, half-done work included: **Project → Backup**, and the other person uses **Projects → + → Create from backup**. If you would rather all label in one place, CVAT Online (app.cvat.ai) has the same tools and export.

**Start/stop:** CVAT runs 18 containers and uses about 3 GB of RAM, so it does **not** start by itself with WSL. Start it with `knr-cvat-start` when you label and stop it with `knr-cvat-stop` afterwards; labels are kept. Don't run CVAT, the sim and training at the same time on a 16 GB laptop. (Installed CVAT before 5 Dec? Run `bash ~/ERC2027_Probe_Detection/wsl_setup/cvat_no_autostart.sh` once.)

## 11. YOLO-OBB: train the probe detector on the GPU

**The easy way:** `cd ~/ERC2027_Probe_Detection && ./probe.sh setup`, then follow `README.md` (`./probe.sh data`, `./probe.sh train`, ...); `./sim.sh` runs the sim tests. Everything below is what those scripts do, for doing it by hand.

**Install by hand (once, about 4 GB of downloads):**

```
bash ~/ERC2027_Probe_Detection/wsl_setup/15_yolo_env.sh    # ~/yolo-venv: Ultralytics + CUDA PyTorch + ONNX
bash ~/ERC2027_Probe_Detection/wsl_setup/16_yolo_test.sh   # 3 GPU epochs on a tiny sample dataset + ONNX export
```

The first must print `GPU available: True`, the second (GPU needed) must end with `=== SMOKE TEST OK` (25 s on an RTX 2050, using 0.8 GB of its 4 GB). Then check MATLAB can load the exported model (needs the ONNX add-on from section 6): `bash ~/ERC2027_Probe_Detection/wsl_setup/17_matlab_onnx_check.sh` must print `ONNX IMPORT OK`.

**Training on the probe dataset by hand** (what `./probe.sh data` and `./probe.sh train` do under the hood; the recipe used for detector v2 in `results/detector_v2`). The photos are not in git (too large): they are in the `probe-photos-v1` release (`organised/` and `recovered/` folders). From the raw stream dumps instead, `dataset_tools/organise_photos.py RAW_DIR <session folder>` makes the session folders (the `*_extra` folders of recovered frames come only from the release); the release reproduces the repo manifests exactly.

```
knr-yolo
cd ~/ERC2027_Probe_Detection
python3 dataset_tools/build_yolo_dataset.py <folder with the session folders> ~/datasets/erc_probes \
        --extra-images <folder with the *_extra session folders>     # splits by location, exclusions applied
python3 dataset_tools/verify_dataset.py ~/datasets/erc_probes <folder with the session folders> <extra folder>
python3 dataset_tools/train_obb.py ~/datasets/erc_probes/data.yaml --name <new run name>
yolo export model=$HOME/yolo_runs/<new run name>/weights/best.pt format=onnx imgsz=480,640 opset=17 simplify=True
```

`train_obb.py` trains at 640 px, up to 150 epochs (stops after 40 without improvement), batch 16, any rotation and flips; results go to `~/yolo_runs/<run name>` (always give a new name, or an old run is overwritten). Export for MATLAB at the size the model is scored at, `YOLO('best.pt').export(format='onnx', opset=17, imgsz=[480,640], simplify=True)` (640x480, what Ultralytics makes of the 4:3 photos): `matlab/probes_v2/detectProbePixelsYolo.m` expects that input by default (`opts.inputSize` for another); point it at a new model with `struct('model', '<path>.onnx')`. Score a model with `dataset_tools/eval_obb.py` (see `results/detector_v2`). Training without an NVIDIA GPU is not supported by `probe.sh` (`train_obb.py` uses `device=0`; CPU training would take many hours).

## WSL troubleshooting

| Symptom | Cause and fix |
|---|---|
| Drone stays on the ground, takeoff returns `result=0`, and PX4 prints **Disarmed by auto preflight disarming** | The drone never entered offboard mode. `DroneControllerMATLAB.set_mode` reports a failed service call as success. Make the `GUIDED` call yourself and check that `flight_mode` reads `Offboard` before arming (section 9). Take off within 10 s of arming. |
| Laptop freezes, `wsl` times out (`WSAETIMEDOUT`) | WSL is out of memory. Stop CVAT (`knr-cvat-stop`), close GUI MATLAB, run `stop_sim.sh`; never run the message build or training alongside the sim. |
| `knr-agent`: container not running | Start `knr-sim` first; it starts the container. |
| Grey Gazebo or camera, or T1 prints `GALLIUM_DRIVER=brak` | The container has no `/dev/dxg`. Recreate it with `--device /dev/dxg -v /usr/lib/wsl:/usr/lib/wsl:ro` (section 3). |
| `matlab: command not found` | MATLAB's `bin` folder isn't on your path: `echo 'export PATH="$HOME/MATLAB/R2026a/bin:$PATH"' >> ~/.bashrc`, then open a new terminal (`ls ~/MATLAB` shows where it installed). |
| MATLAB prints a stream of **Lost messages on topic /rgb_camera/image** | Normal for 1080p frames over UDP with best-effort delivery. Frames still arrive. |
| `git clone` asks for a password or says repository not found | Check the URL. If the repo has been made private: log in with `gh auth login` and get access. |
| Whole laptop lags, Windows Task Manager shows memory nearly full and a big `vmmemWSL` | CVAT or the sim is running in the background, or WSL is holding cache. `knr-cvat-stop`, `stop_sim.sh`; check `.wslconfig` has `autoMemoryReclaim=gradual` (section 1), then `wsl --shutdown` in PowerShell. |
| CVAT page doesn't load at localhost:8080 | `cd ~/cvat && docker compose ps`: all containers should be Up. Start them with `knr-cvat-start`; first start after install takes a minute. |
| `GPU available: False` in section 11 | Update the Windows NVIDIA driver and run `wsl --shutdown`; `nvidia-smi` in Ubuntu must show the GPU. |
| `17_matlab_onnx_check.sh`: `Undefined function 'importNetworkFromONNX'` | The ONNX add-on isn't installed: `knr-matlab`, then Home → Add-Ons → "Deep Learning Toolbox Converter for ONNX Model Format" → Install (section 6). |
| Training stops with `CUDA out of memory` | `BATCH=8 ./probe.sh train` (or 4); close anything else using the GPU (Gazebo). Don't lower the image size: the MATLAB detector expects 640. |
