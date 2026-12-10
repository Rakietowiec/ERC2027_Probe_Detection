#!/usr/bin/env bash
docker exec knr_drone_px4 bash -c "pkill -9 -f '[g]z sim'; pkill -9 -x px4; pkill -9 -f '[r]os_gz_bridge'; pkill -9 -f '[M]icroXRCEAgent'; pkill -9 -f '[d]rone_handler_px4'; echo container cleaned"
pkill -f QGroundControl && echo QGC stopped
sleep 3; free -h | sed -n 2,3p
