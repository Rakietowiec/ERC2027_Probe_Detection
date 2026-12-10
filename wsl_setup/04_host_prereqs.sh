#!/usr/bin/env bash
[ "$(id -u)" = 0 ] || { echo "run with sudo:  sudo bash wsl_setup/04_host_prereqs.sh"; exit 1; }
U=${SUDO_USER:-root}; H=$(getent passwd "$U" | cut -d: -f6)
L=${KNR_LOG_DIR:-$H/knr_logs}; mkdir -p "$L"   # logs in the calling user's ~/knr_logs (set KNR_LOG_DIR to change)
set -e
exec > >(tee "$L/04_host_prereqs.log") 2>&1
echo "=== $(date) host prerequisites"
export DEBIAN_FRONTEND=noninteractive
apt-get update
apt-get install -y software-properties-common unzip curl gcc-12 g++-12 python3-dev libpython3-dev python3-numpy libfuse2 libxcb-xinerama0 libxkbcommon-x11-0 libxcb-cursor0
add-apt-repository -y ppa:deadsnakes/ppa
apt-get update
apt-get install -y python3.10 python3.10-dev python3.10-venv
PKGS="ca-certificates libasound2t64 libc6 libcairo-gobject2 libcairo2 libcap2 libcups2t64 libdrm2 libfontconfig1 libgbm1 libgdk-pixbuf-2.0-0 libgl1 libglib2.0-0t64 libgstreamer-plugins-base1.0-0 libgstreamer1.0-0 libgtk-3-0t64 libice6 libnspr4 libnss3 libodbc2 libpam0g libpango-1.0-0 libpangocairo-1.0-0 libpangoft2-1.0-0 libsndfile1 libuuid1 libwayland-client0 libxcomposite1 libxcursor1 libxdamage1 libxfixes3 libxft2 libxinerama1 libxrandr2 libxt6t64 libxtst6 libxxf86vm1 libsecret-1-0 libxkbfile1 locales locales-all make net-tools procps xdg-utils"
AVAIL=$(for p in $PKGS; do apt-cache show $p >/dev/null 2>&1 && echo $p; done)
echo "MATLAB runtime libs: $(echo $AVAIL | wc -w) of $(echo $PKGS | wc -w) available"
apt-get install -y $AVAIL
/usr/bin/python3.10 --version; gcc-12 --version | head -1; g++-12 --version | head -1
echo "=== DONE OK"
