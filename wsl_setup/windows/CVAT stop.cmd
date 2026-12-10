@echo off
echo Stopping CVAT (labels are kept)...
wsl -d Ubuntu-24.04 -e bash -c "cd ~/cvat && docker compose stop"
timeout /t 5
