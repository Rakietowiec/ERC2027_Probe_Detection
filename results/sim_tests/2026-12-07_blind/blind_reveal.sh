#!/bin/bash
# Score the blind flight against the hidden Gazebo truth (run only after result.sha256 was written).
set -eu
B=~/knr_probe/blind/20261207_152649; D=~/knr_probe/sim/live_yolo_3.5m_20261207_1527; R=$(cd "$(dirname "$0")/../../.." && pwd)   # repo root
sha256sum -c $B/truth.sha256 $B/result.sha256
ONNX=$R/models/probe_obb_v2_480x640.onnx; M=$(command -v matlab || ls ~/MATLAB/R2026a/bin/matlab ~/bin/matlab 2>/dev/null | head -1)
cd $R
KNR_FRAMES=$D/frames KNR_DETECTOR=yolo KNR_MODEL="$ONNX" KNR_OUT=$D/proof_blind KNR_FLYOVER=$B \
  CC=/usr/bin/gcc-12 CXX=/usr/bin/g++-12 "$M" -batch "run('$R/matlab/probes_v2/eval/annotate_run.m')" > $D/proof_blind.log 2>&1 || { tail -20 $D/proof_blind.log; exit 1; }
cat $D/proof_blind/summary.txt
echo "--- truth (Gazebo, probe centres N/E from gz_poses.txt) ---"
grep -A3 "Name: probe" $B/gz_poses.txt | grep -E "Name|\[" | paste - - - 
