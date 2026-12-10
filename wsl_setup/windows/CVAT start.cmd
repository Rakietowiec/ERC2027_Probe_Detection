@echo off
echo Starting CVAT (takes about a minute)...
wsl -d Ubuntu-24.04 -e bash -c "cd ~/cvat && docker compose start && until curl -fs http://localhost:8080/api/server/about >/dev/null; do sleep 3; done"
start "" http://localhost:8080
echo CVAT is running at http://localhost:8080 - use "CVAT stop" when you are done labelling.
timeout /t 10
