#!/usr/bin/env bash
# Stop CVAT from starting by itself every time WSL boots (it uses several GB of RAM).
# Writes ~/cvat/docker-compose.override.yml (restart: "no" for every service) and applies it
# to the existing containers. Start CVAT only when labelling: knr-cvat-start / knr-cvat-stop.
set -e
cd "${CVAT_DIR:-$HOME/cvat}"
{ echo "# written by wsl_setup/cvat_no_autostart.sh: CVAT starts only when you start it"; echo "services:"
  for s in $(docker compose -f docker-compose.yml config --services); do printf '  %s:\n    restart: "no"\n' "$s"; done; } > docker-compose.override.yml
ids=$(docker compose ps -a -q); [ -n "$ids" ] && docker update --restart=no $ids > /dev/null
echo "auto-start disabled for $(docker compose -f docker-compose.yml config --services | wc -l) CVAT services"
