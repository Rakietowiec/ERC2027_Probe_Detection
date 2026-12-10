#!/usr/bin/env bash
L=${KNR_LOG_DIR:-$HOME/knr_logs}; mkdir -p "$L"   # logs (set KNR_LOG_DIR to change)
# QGroundControl (PX4 needs its heartbeat to arm)
~/Dron_symulacja/scripts/start_sim/QGroundControl-x86_64.AppImage > $L/qgc.log 2>&1
