#!/usr/bin/env bash
L=${KNR_LOG_DIR:-$HOME/knr_logs}; mkdir -p "$L"   # logs (set KNR_LOG_DIR to change)
set -e
exec > >(tee $L/05_px4_build.log) 2>&1
echo "=== $(date) PX4 build + QGC"
cd ~/Dron_symulacja/scripts/start_sim
[ -f QGroundControl-x86_64.AppImage ] || wget -q https://d176tv9ibo4jno.cloudfront.net/latest/QGroundControl-x86_64.AppImage
chmod +x QGroundControl-x86_64.AppImage && ls -la QGroundControl-x86_64.AppImage
docker start knr_drone_px4 >/dev/null
docker exec knr_drone_px4 bash -lc "cd /root/Dron_symulacja/KNR_Drone_PX4_Autopilot && git describe --always --tags && make px4_sitl j=8"
echo "=== DONE OK"
