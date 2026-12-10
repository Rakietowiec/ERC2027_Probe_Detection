#!/usr/bin/env bash
L=${KNR_LOG_DIR:-$HOME/knr_logs}; mkdir -p "$L"   # logs (set KNR_LOG_DIR to change)
# T1: PX4 SITL + Gazebo (ERC_test) + camera bridge
xhost +local: >/dev/null 2>&1
export PX4_DIR=/root/Dron_symulacja/KNR_Drone_PX4_Autopilot
bash ~/Dron_symulacja/scripts/WSL_scripts/run_px4_sim_erc.sh 2>&1 | tee $L/T1_sim.log
