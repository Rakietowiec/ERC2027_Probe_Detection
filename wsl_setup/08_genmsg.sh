#!/usr/bin/env bash
D=$(cd "$(dirname "$0")" && pwd)                 # this folder (wsl_setup)
L=${KNR_LOG_DIR:-$HOME/knr_logs}; mkdir -p "$L"   # logs (set KNR_LOG_DIR to change)
MATLAB=${MATLAB:-$(command -v matlab || ls ~/MATLAB/R2026a/bin/matlab ~/bin/matlab 2>/dev/null | head -1)}
export CC=/usr/bin/gcc-12 CXX=/usr/bin/g++-12
"$MATLAB" -batch "run('$D/build_msgs.m')" 2>&1 | tee $L/08_genmsg.log
