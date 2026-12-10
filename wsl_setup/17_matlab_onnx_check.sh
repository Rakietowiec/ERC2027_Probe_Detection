#!/usr/bin/env bash
# Check that MATLAB (in WSL) can load and run the YOLO-OBB ONNX model from 16_yolo_test.sh.
# Needs the free add-on "Deep Learning Toolbox Converter for ONNX Model Format" (setup guide, section 6).
# Other model: ONNX_MODEL=/path/to/best.onnx bash 17_matlab_onnx_check.sh
D=$(cd "$(dirname "$0")" && pwd)
L=${KNR_LOG_DIR:-$HOME/knr_logs}; mkdir -p "$L"
MATLAB=${MATLAB:-$(command -v matlab || ls ~/MATLAB/R2026a/bin/matlab ~/bin/matlab 2>/dev/null | head -1)}
"$MATLAB" -batch "run('$D/onnx_check.m')" 2>&1 | grep -v "qt.qpa" | tee "$L/17_matlab_onnx_check.log"
