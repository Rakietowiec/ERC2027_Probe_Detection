#!/usr/bin/env bash
# Self-hosted CVAT (annotation tool) in WSL, using the Docker Engine from 02_docker.sh.
# Installs the latest stable release into ~/cvat and starts it at http://localhost:8080
# Re-running is safe: it only starts the containers if CVAT is already there.
set -e
LOGDIR=${KNR_LOG_DIR:-$HOME/knr_logs}; mkdir -p "$LOGDIR"
exec > >(tee "$LOGDIR/14_cvat.log") 2>&1
CVAT_DIR=${CVAT_DIR:-$HOME/cvat}
echo "=== $(date) CVAT install/start"
if [ ! -d "$CVAT_DIR" ]; then
  TAG=$(git ls-remote --tags --refs --sort=-v:refname https://github.com/cvat-ai/cvat 'v2.*' | sed 's#.*/##' | grep -vE 'rc|alpha|beta' | head -1)
  echo "latest CVAT release: $TAG"
  git clone --depth 1 -b "$TAG" https://github.com/cvat-ai/cvat "$CVAT_DIR"
fi
cd "$CVAT_DIR"
TAG=$(git describe --tags --exact-match 2>/dev/null || git rev-parse --abbrev-ref HEAD)
echo "CVAT version: $TAG"
# CVAT's containers default to "restart: always", i.e. they start with every WSL boot and eat
# several GB of RAM. Turn that off: start CVAT only when labelling (knr-cvat-start / knr-cvat-stop).
{ echo "# written by wsl_setup/14_cvat.sh: CVAT starts only when you start it"; echo "services:"
  for s in $(docker compose -f docker-compose.yml config --services); do printf '  %s:\n    restart: "no"\n' "$s"; done; } > docker-compose.override.yml
CVAT_VERSION=$TAG docker compose up -d
echo "waiting for the CVAT server..."
for i in $(seq 1 90); do
  if curl -fs http://localhost:8080/api/server/about > /dev/null; then echo "CVAT is up after $((i*5)) s"; break; fi
  sleep 5
done
curl -fs http://localhost:8080/api/server/about && echo
docker compose ps --format '{{.Name}}: {{.Status}}'
grep -q "knr-cvat-start" ~/.bashrc || cat >> ~/.bashrc << 'EOF2'
alias knr-cvat-start='cd ~/cvat && docker compose start; cd - > /dev/null'
alias knr-cvat-stop='cd ~/cvat && docker compose stop; cd - > /dev/null'
EOF2
echo "=== DONE OK  ->  open http://localhost:8080 in Chrome on Windows"
echo "    CVAT does not auto-start: knr-cvat-start / knr-cvat-stop (or docker compose start/stop in ~/cvat)"
