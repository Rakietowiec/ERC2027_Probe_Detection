#!/usr/bin/env bash
docker exec knr_drone_px4 bash -c 'source /opt/ros/jazzy/setup.bash && source ~/ros_ws/install/setup.bash
ros2 topic list | grep -E "vehicle_odometry|rgb_camera|knr_hardware"
echo "--- actions"; ros2 action list
echo "--- odometry position"; timeout 10 ros2 topic echo --once /fmu/out/vehicle_odometry --field position
echo "--- camera rate"; timeout 8 ros2 topic hz /rgb_camera/image 2>&1 | grep average | tail -1
echo "--- gazebo real-time factor"; export GZ_CONFIG_PATH=/usr/share/gz; timeout 6 gz topic -e -n 1 -t /stats 2>/dev/null | grep real_time_factor'
