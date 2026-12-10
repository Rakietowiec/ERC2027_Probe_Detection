#!/usr/bin/env bash
L=${KNR_LOG_DIR:-$HOME/knr_logs}; mkdir -p "$L"   # logs (set KNR_LOG_DIR to change)
# T2: MicroXRCE-DDS agent (waits for the container and PX4 first)
echo ">> waiting for container + PX4..."
until docker exec knr_drone_px4 pgrep -x px4 >/dev/null 2>&1; do sleep 3; done
sleep 5
bash ~/Dron_symulacja/scripts/run_microxrce.sh 2>&1 | tee $L/T2_agent.log
