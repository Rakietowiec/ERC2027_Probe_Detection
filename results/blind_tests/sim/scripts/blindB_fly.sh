#!/bin/bash
# Part B flight on hidden layout N (sim running, layout applied):
#   our mission (detectProbes_v2, YOLO, 3.5 m) flies and saves its answer;
#   last year's code (v1) is applied to the same saved frames.
# Nothing is scored here; the answers are locked with sha256.
set -u
N=$1; S=$(cd "$(dirname "$0")" && pwd); R=$(cd "$S/../../../.." && pwd)    # this folder; repo root
A=~/knr_probe/blindB/answers/L$N; mkdir -p "$A/v2" "$A/v1"
M=${MATLAB:-$HOME/bin/matlab}; export CC=/usr/bin/gcc-12 CXX=/usr/bin/g++-12
FH="@(I) detectProbePixelsYolo(I, struct('model', '$R/models/probe_obb_v2_480x640.onnx'))"
"$M" -batch "addpath('$R/matlab', '$R/matlab/probes_v2'); [p, flight] = detectProbes_v2(struct('detector', $FH, 'scanAlt', 3.5, 'saveDir', '$A/v2/frames')); save('$A/v2/result.mat','p','flight'); fid=fopen('$A/v2/result.csv','w'); fprintf(fid,'N,E,n\n'); for k=1:numel(p), fprintf(fid,'%.4f,%.4f,%d\n',p(k).N,p(k).E,p(k).n); end; fclose(fid); disp('=== V2 DONE')" > "$A/v2/mission.log" 2>&1
"$M" -batch "addpath('$S', '$R/matlab'); v1_offline('$A/v2/frames', '$A/v1/result.csv'); disp('=== V1 DONE')" > "$A/v1/v1.log" 2>&1
cd "$A" && sha256sum v2/result.csv v2/result.mat v1/result.csv > answers.sha256
grep -h "=== V2 DONE\|=== V1 DONE\|^WARNING" v2/mission.log v1/v1.log; grep -c . v2/result.csv v1/result.csv
cut -c1-16 answers.sha256
