@echo off
echo Stopping CVAT and the sim, then shutting WSL down to free all its memory...
wsl -d Ubuntu-24.04 -e bash -c "cd ~/cvat 2>/dev/null && docker compose stop; docker stop knr_drone_px4 2>/dev/null"
wsl --shutdown
echo Done.
timeout /t 5
