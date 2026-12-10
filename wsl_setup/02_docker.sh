#!/usr/bin/env bash
L=${KNR_LOG_DIR:-$HOME/knr_logs}; mkdir -p "$L"   # logs (set KNR_LOG_DIR to change)
set -e
exec > >(tee $L/02_docker.log) 2>&1
echo "=== $(date) Docker + NVIDIA toolkit"
apt-get update
apt-get install -y ca-certificates curl git gh x11-xserver-utils gnupg   # gh: GitHub CLI (login, in case the repo is private)
install -m 0755 -d /etc/apt/keyrings
curl -fsSL https://download.docker.com/linux/ubuntu/gpg -o /etc/apt/keyrings/docker.asc
chmod a+r /etc/apt/keyrings/docker.asc
echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.asc] https://download.docker.com/linux/ubuntu $(. /etc/os-release && echo "${UBUNTU_CODENAME:-$VERSION_CODENAME}") stable" > /etc/apt/sources.list.d/docker.list
curl -fsSL https://nvidia.github.io/libnvidia-container/gpgkey | gpg --yes --dearmor -o /usr/share/keyrings/nvidia-container-toolkit-keyring.gpg
curl -s -L https://nvidia.github.io/libnvidia-container/stable/deb/nvidia-container-toolkit.list | sed 's#deb https://#deb [signed-by=/usr/share/keyrings/nvidia-container-toolkit-keyring.gpg] https://#g' > /etc/apt/sources.list.d/nvidia-container-toolkit.list
apt-get update
apt-get install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin nvidia-container-toolkit
usermod -aG docker "${TARGET_USER:-${SUDO_USER:-$(id -nu 1000)}}"   # your WSL user
nvidia-ctk runtime configure --runtime=docker
systemctl restart docker
docker run --rm hello-world | grep -m1 "Hello from Docker"
docker run --rm --gpus all ubuntu nvidia-smi --query-gpu=name --format=csv,noheader
echo "=== DONE OK"
