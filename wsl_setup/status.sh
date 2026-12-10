#!/usr/bin/env bash
L=${KNR_LOG_DIR:-$HOME/knr_logs}; mkdir -p "$L"   # logs (set KNR_LOG_DIR to change)
date +%H:%M; free -g | sed -n 2p
docker exec knr_drone_px4 bash -c 'pgrep -x px4 >/dev/null && echo PX4_UP; pgrep -f MicroXRCEAgent >/dev/null && echo AGENT_UP; pgrep -f drone_handler_px4 >/dev/null && echo HANDLER_UP; pgrep -f parameter_bridge >/dev/null && echo BRIDGE_UP'
pgrep -f QGroundControl >/dev/null && echo QGC_UP
grep -aE "Ready for takeoff|ERROR|BLAD" $L/T1_sim.log | tail -3
echo "--- handler:"; tail -c 300 $L/T3_handler.log 2>/dev/null
