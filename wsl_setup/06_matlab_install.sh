#!/usr/bin/env bash
L=${KNR_LOG_DIR:-$HOME/knr_logs}; mkdir -p "$L"   # logs (set KNR_LOG_DIR to change)
set -e
exec > >(tee $L/06_matlab_install.log) 2>&1
echo "=== $(date) MATLAB installer"
mkdir -p ~/matlab_installer ~/MATLAB
# the Linux installer zip downloaded on Windows (override with MATLAB_ZIP=/path/to/zip)
MATLAB_ZIP=${MATLAB_ZIP:-$(ls -t /mnt/c/Users/*/Downloads/matlab_R20*_Linux.zip 2>/dev/null | head -1)}
echo "installer zip: ${MATLAB_ZIP:?not found - set MATLAB_ZIP}"
unzip -qo "$MATLAB_ZIP" -d ~/matlab_installer
ls ~/matlab_installer | head
echo "DESTINATION FOLDER TO USE IN THE INSTALLER: $HOME/MATLAB/R2026a"
cd ~/matlab_installer && ./install
echo "=== installer exited"
