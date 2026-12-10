#!/usr/bin/env bash
L=${KNR_LOG_DIR:-$HOME/knr_logs}; mkdir -p "$L"   # logs (set KNR_LOG_DIR to change)
set -e
exec > >(tee $L/03_repo_container.log) 2>&1
echo "=== $(date) repo + container (user $(whoami), groups: $(id -nG))"
cd ~
REPO_URL=${REPO_URL:-https://github.com/KNR-PW/Dron_symulacja.git}   # the team's sim repo (PX4, Gazebo world, ROS 2); the probe work is in ERC2027_Probe_Detection
if [ ! -d ~/Dron_symulacja ]; then git clone --recursive --progress "$REPO_URL" ~/Dron_symulacja; else (cd ~/Dron_symulacja && git pull && git submodule sync --recursive && git submodule update --init --recursive); fi
ls ~/Dron_symulacja/KNR_Drone_PX4_Autopilot/Tools/simulation/gz/worlds/ERC_test.sdf
docker pull dierust/knr_px4_sim:latest
if ! docker ps -a --format "{{.Names}}" | grep -qx knr_drone_px4; then
  docker run -dit --name knr_drone_px4 --network host --shm-size=1g \
    --gpus all -e NVIDIA_DRIVER_CAPABILITIES=all -e NVIDIA_VISIBLE_DEVICES=all \
    --device /dev/dxg -v /usr/lib/wsl:/usr/lib/wsl:ro \
    -e DISPLAY=$DISPLAY -v /tmp/.X11-unix:/tmp/.X11-unix:rw \
    -v $HOME/Dron_symulacja:/root/Dron_symulacja:rw \
    -v $HOME/Dron_symulacja/src:/root/ros_ws/src:rw \
    dierust/knr_px4_sim:latest
fi
docker start knr_drone_px4 >/dev/null
docker exec knr_drone_px4 git config --global --add safe.directory "*"
docker exec knr_drone_px4 bash -c 'grep -q ros_ws/install/setup.bash ~/.bashrc || echo "source ~/ros_ws/install/setup.bash 2>/dev/null" >> ~/.bashrc'
docker exec knr_drone_px4 bash -c 'echo "numpy==$(python3 -c "import numpy; print(numpy.__version__)")" > /root/pip-constraints.txt; cat /root/pip-constraints.txt'
if docker exec knr_drone_px4 bash -c 'export GZ_CONFIG_PATH=/usr/share/gz; gz sim --help 2>/dev/null | grep -q "Run and manage Gazebo" && python3 -c "import kconfiglib, em"' ; then
  echo "=== Gazebo and PX4 python deps already in the image"
else
  echo "=== installing PX4 sim toolchain in the container (large download)"
  docker exec -e RUNS_IN_DOCKER=true -e DEBIAN_FRONTEND=noninteractive -e PIP_CONSTRAINT=/root/pip-constraints.txt knr_drone_px4 bash -c 'cd /root/Dron_symulacja/KNR_Drone_PX4_Autopilot && bash Tools/setup/ubuntu.sh --no-nuttx'
fi
docker exec knr_drone_px4 bash -c 'export GZ_CONFIG_PATH=/usr/share/gz; gz sim --help 2>/dev/null | grep -q "Run and manage Gazebo" && echo "Gazebo: OK"; python3 -c "import kconfiglib, em" && echo "PX4 Python deps: OK"'
docker commit knr_drone_px4 knr_px4_sim:fixed
if ! grep -q ">>> KNR drone sim >>>" ~/.bashrc; then cat >> ~/.bashrc << 'EOF'

# >>> KNR drone sim >>>
xhost +local: > /dev/null 2>&1
export PX4_DIR=/root/Dron_symulacja/KNR_Drone_PX4_Autopilot
alias knr-sim='bash ~/Dron_symulacja/scripts/WSL_scripts/run_px4_sim_erc.sh'
alias knr-agent='bash ~/Dron_symulacja/scripts/run_microxrce.sh'
alias knr-handler='docker exec -it knr_drone_px4 bash -c "source /opt/ros/jazzy/setup.bash && source ~/ros_ws/install/setup.bash && ros2 run drone_hardware drone_handler_px4"'
alias knr-shell='docker exec -it knr_drone_px4 bash'
alias knr-qgc='~/Dron_symulacja/scripts/start_sim/QGroundControl-x86_64.AppImage > /dev/null 2>&1 &'
alias knr-matlab='CC=/usr/bin/gcc-12 CXX=/usr/bin/g++-12 matlab'
# <<< KNR drone sim <<<
EOF
fi
echo "=== DONE OK"
