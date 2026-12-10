#!/usr/bin/env bash
L=${KNR_LOG_DIR:-$HOME/knr_logs}; mkdir -p "$L"   # logs (set KNR_LOG_DIR to change)
# T3: drone_handler_px4 (waits for the agent first)
echo ">> waiting for MicroXRCE agent..."
until docker exec knr_drone_px4 pgrep -f MicroXRCEAgent >/dev/null 2>&1; do sleep 3; done
sleep 10
docker exec -it knr_drone_px4 bash -c "source /opt/ros/jazzy/setup.bash && source ~/ros_ws/install/setup.bash && ros2 run drone_hardware drone_handler_px4" 2>&1 | tee $L/T3_handler.log
