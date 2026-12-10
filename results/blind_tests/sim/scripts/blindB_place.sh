#!/bin/bash
# Part B: hidden random probe layout N in the running sim. Prints only a checksum.
# Truth (probe, marker and drone poses as Gazebo reports them) goes to ~/knr_probe/blindB/truth/L<N>/.
set -euo pipefail
N=$1; C=knr_drone_px4; W=ERC_test
T=~/knr_probe/blindB/truth/L$N; mkdir -p "$T"
gzp() { docker exec $C bash -c "export GZ_CONFIG_PATH=/usr/share/gz; gz model -m $1 -p 2>/dev/null"; }
DRONE=$(docker exec $C bash -c "export GZ_CONFIG_PATH=/usr/share/gz; gz model --list 2>/dev/null" | grep -o 'x500[A-Za-z0-9_]*' | head -1)
for p in probe_1 probe_2 probe_3; do gzp $p | python3 -c 'import sys,re
v=re.findall(r"\[([-0-9.e ]+)\]",sys.stdin.read()); print(" ".join(v[-2].split()+v[-1].split()))' > "$T/.before_$p"; done
# random layout inside the sector map (East -1.4..1.4 m, North -1.4..1.4 m), >= 0.6 m from the marker, >= 0.9 m apart
python3 - > "$T/.req" <<'P'
import secrets, math
r = secrets.SystemRandom(); pts = []
while len(pts) < 3:
    e, n = r.uniform(-1.4, 1.4), r.uniform(-1.4, 1.4)
    if math.hypot(e, n) >= 0.6 and all(math.hypot(e-a, n-b) >= 0.9 for a, b in pts): pts.append((e, n))
for e, n in pts: print(f"{e:.4f} {n:.4f} {r.uniform(-math.pi, math.pi):.4f}")
P
bash "$(dirname "$0")/blindB_apply.sh" $N
