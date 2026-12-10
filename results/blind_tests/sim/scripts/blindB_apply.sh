#!/bin/bash
# (Re)apply hidden layout N (after a fresh sim start). Prints only pass/fail and a checksum.
set -euo pipefail
N=$1; C=knr_drone_px4; W=ERC_test; T=~/knr_probe/blindB/truth/L$N
gzp() { docker exec $C bash -c "export GZ_CONFIG_PATH=/usr/share/gz; gz model -m $1 -p 2>/dev/null"; }
DRONE=$(docker exec $C bash -c "export GZ_CONFIG_PATH=/usr/share/gz; gz model --list 2>/dev/null" | grep -o 'x500[A-Za-z0-9_]*' | head -1)
i=0
while read -r e n yaw; do
  i=$((i+1)); p=probe_$i
  read -r x0 y0 z0 R0 P0 Y0 < "$T/.before_$p"
  q=$(python3 -c "import math
r,p,y=$R0,$P0,$yaw
cr,sr,cp,sp,cy,sy=math.cos(r/2),math.sin(r/2),math.cos(p/2),math.sin(p/2),math.cos(y/2),math.sin(y/2)
print(f'x: {sr*cp*cy-cr*sp*sy:.6f}, y: {cr*sp*cy+sr*cp*sy:.6f}, z: {cr*cp*sy-sr*sp*cy:.6f}, w: {cr*cp*cy+sr*sp*sy:.6f}')")
  docker exec $C bash -c "export GZ_CONFIG_PATH=/usr/share/gz; gz service -s /world/$W/set_pose --reqtype gz.msgs.Pose --reptype gz.msgs.Boolean --timeout 3000 --req 'name: \"$p\", position: {x: $e, y: $n, z: $z0}, orientation: {$q}'" > /dev/null 2>&1
done < "$T/.req"
sleep 3
for p in probe_1 probe_2 probe_3 aruco_liftoff $DRONE; do echo "## $p"; gzp $p; done > "$T/gz_poses.txt"
python3 - "$T" <<'P'
import sys, re, math
T = sys.argv[1]; req = [list(map(float, l.split())) for l in open(T + "/.req")]
t = open(T + "/gz_poses.txt").read(); ok = True
for i, (e, n, _) in enumerate(req, 1):
    m = re.search(rf"Name: probe_{i}\s*\n[^\n]*\n\s*\[([^\]]+)\]", t); x, y = map(float, m.group(1).split()[:2])
    ok &= math.hypot(x - e, y - n) < 0.05
print("LAYOUT PLACED" if ok else "PLACEMENT FAILED")
P
sha256sum "$T/gz_poses.txt" | cut -c1-16
