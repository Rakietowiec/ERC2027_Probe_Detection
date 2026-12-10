#!/bin/bash
# Blind test setup: move probe_1..3 in the running Gazebo world to random positions chosen here,
# save the true poses read back from Gazebo, and print ONLY a checksum (no coordinates), so the
# person running the mission and scoring it cannot know where the probes are until the result is saved.
set -euo pipefail
C=knr_drone_px4; W=ERC_test
OUT=~/knr_probe/blind/$(date +%Y%m%d_%H%M%S); mkdir -p "$OUT"
gzp() { docker exec $C bash -c "export GZ_CONFIG_PATH=/usr/share/gz; gz model -m $1 -p 2>/dev/null"; }
pose_of() { gzp $1 | python3 -c 'import sys,re
t=sys.stdin.read(); v=re.findall(r"\[([-0-9.e ]+)\]",t); print(" ".join(v[-2].split()+v[-1].split()))'; }
for p in probe_1 probe_2 probe_3; do pose_of $p > "$OUT/.before_$p"; done
# random layout: inside the area the 3 waypoints see (East -2.2..2.2 m, North -1.6..1.6 m),
# >= 0.7 m from the marker and >= 1.0 m apart, random heading; roll/pitch/height as the probe lies now
python3 - "$OUT" <<'P' > "$OUT/.req"
import secrets, math, sys
r = secrets.SystemRandom(); pts = []
while len(pts) < 3:
    e, n = r.uniform(-2.2, 2.2), r.uniform(-1.6, 1.6)
    if math.hypot(e, n) >= 0.7 and all(math.hypot(e-a, n-b) >= 1.0 for a, b in pts): pts.append((e, n))
for e, n in pts: print(f"{e:.4f} {n:.4f} {r.uniform(-math.pi, math.pi):.4f}")
P
i=0
while read -r e n yaw; do
  i=$((i+1)); p=probe_$i
  read -r x0 y0 z0 R0 P0 Y0 < "$OUT/.before_$p"
  q=$(python3 -c "import math
r,p,y=$R0,$P0,$yaw
cr,sr,cp,sp,cy,sy=math.cos(r/2),math.sin(r/2),math.cos(p/2),math.sin(p/2),math.cos(y/2),math.sin(y/2)
print(f'x: {sr*cp*cy-cr*sp*sy:.6f}, y: {cr*sp*cy+sr*cp*sy:.6f}, z: {cr*cp*sy-sr*sp*cy:.6f}, w: {cr*cp*cy+sr*sp*sy:.6f}')")
  docker exec $C bash -c "export GZ_CONFIG_PATH=/usr/share/gz; gz service -s /world/$W/set_pose --reqtype gz.msgs.Pose --reptype gz.msgs.Boolean --timeout 3000 --req 'name: \"$p\", position: {x: $e, y: $n, z: $z0}, orientation: {$q}'" > "$OUT/.svc_$p" 2>&1
done < "$OUT/.req"
sleep 3
# truth = what Gazebo reports now, in the same format as data/flyover1/gz_poses.txt
for p in probe_1 probe_2 probe_3 aruco_liftoff; do echo "## $p"; gzp $p; done > "$OUT/gz_poses.txt"
# self-check without printing coordinates: each probe moved > 0.3 m and sits within 5 cm of the request
python3 - "$OUT" <<'P'
import sys, re, math
o = sys.argv[1]; req = [list(map(float, l.split())) for l in open(o + "/.req")]
t = open(o + "/gz_poses.txt").read(); ok = True
for i, (e, n, _) in enumerate(req, 1):
    m = re.search(rf"Name: probe_{i}\s*\n[^\n]*\n\s*\[([^\]]+)\]", t); x, y = map(float, m.group(1).split()[:2])
    b = list(map(float, open(f"{o}/.before_probe_{i}").read().split()))
    moved, at = math.hypot(x - b[0], y - b[1]), math.hypot(x - e, y - n)
    good = moved > 0.3 and at < 0.05; ok &= good
    print(f"probe_{i}: {'moved OK' if good else 'NOT MOVED AS ASKED'}")
print("ALL PLACED" if ok else "PLACEMENT FAILED")
P
cp "$(dirname "$0")/../../../data/flyover1/meta.mat" "$OUT/" || echo "note: meta.mat not copied"
sha256sum "$OUT/gz_poses.txt" | tee "$OUT/truth.sha256"
echo "BLIND_DIR=$OUT"
