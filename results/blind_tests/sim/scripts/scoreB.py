"""Part B scoring (fixed before any blind flight).

Truth: Gazebo poses saved when the layout was placed (truth/L<N>/gz_poses.txt): each probe's visual centre
(model pose + R * [0, 0, -0.097] m, as in matlab/probes_v2/eval/annotate_run.m), marker 101 (aruco_liftoff)
(the drone pose is saved too). Gazebo x = East, y = North. Everything is put in metres from marker 101.

Answers (answers/L<N>/):
  v2/result.csv  N,E from marker 101 (our mission)
  v1/result.csv  N,E from marker 101 (last year's code on the same frames)

Matching: one-to-one, nearest first, within MATCH m. Correct = matched; false = reported but unmatched;
missed = true probe unmatched. Error = distance for each correct probe.
Median: the usual median (mean of the two middle values for an even count). The first scoring run took the
upper middle value instead, which changed only v1's total (48.0 cm printed; 32.9 cm is the median).
usage: python3 scoreB.py TRUTH_ROOT ANSWERS_ROOT L1 L2 ...
"""
import csv, math, os, re, statistics, sys

MATCH = 0.5


def poses(path):
    t = open(path).read(); out = {}
    for blk in re.split(r"## ", t)[1:]:
        name = blk.split()[0]
        v = re.findall(r"\[([-0-9.e ]+)\]", blk)
        if len(v) >= 2:
            out[name] = list(map(float, v[-2].split())) + list(map(float, v[-1].split()))
    return out


def visual_centre(p):
    x, y, z, r, pi, yw = p
    cr, sr, cp, sp, cy, sy = math.cos(r), math.sin(r), math.cos(pi), math.sin(pi), math.cos(yw), math.sin(yw)
    # R = Rz(y) Ry(p) Rx(r); third column times -0.097
    c3 = (cy * sp * cr + sy * sr, sy * sp * cr - cy * sr, cp * cr)
    return x - 0.097 * c3[0], y - 0.097 * c3[1]


def match(rep, true):
    pairs = sorted((math.hypot(a[0] - b[0], a[1] - b[1]), i, j) for i, a in enumerate(rep) for j, b in enumerate(true))
    ur, ut, errs = set(), set(), []
    for d, i, j in pairs:
        if d <= MATCH and i not in ur and j not in ut:
            ur.add(i); ut.add(j); errs.append(d)
    return len(errs), len(rep) - len(errs), len(true) - len(errs), errs


def main():
    TR, AN, layouts = sys.argv[1], sys.argv[2], sys.argv[3:]
    tot = {}
    for L in layouts:
        P = poses(os.path.join(TR, L, "gz_poses.txt"))
        mx, my = P["aruco_liftoff"][0], P["aruco_liftoff"][1]
        true = []
        for k in ("probe_1", "probe_2", "probe_3"):
            vx, vy = visual_centre(P[k]); true.append((vy - my, vx - mx))   # (N, E) from marker
        ans = {}
        for name in ("v1", "v2"):
            f = os.path.join(AN, L, name, "result.csv")
            ans[name] = [(float(r["N"]), float(r["E"])) for r in csv.DictReader(open(f))] if os.path.exists(f) else None
        print(f"== layout {L}  true probes (N,E from marker): " + "  ".join(f"({n:+.2f},{e:+.2f})" for n, e in true))
        for name in ("v1", "v2"):
            rep = ans[name]
            if rep is None:
                print(f"   {name:8s} no answer file"); continue
            c, fp, ms, errs = match(rep, true)
            t = tot.setdefault(name, [0, 0, 0, []]); t[0] += c; t[1] += fp; t[2] += ms; t[3] += errs
            print(f"   {name:8s} reported {len(rep)}: correct {c}, false {fp}, missed {ms}, errors "
                  + ", ".join(f"{100*e:.1f} cm" for e in sorted(errs)))
    print("== total")
    for name, (c, fp, ms, errs) in tot.items():
        e = sorted(errs)
        med = statistics.median(e) if e else float("nan")
        print(f"   {name:8s} correct {c}, false {fp}, missed {ms}, median error {100*med:.1f} cm, max {100*max(e) if e else float('nan'):.1f} cm")


if __name__ == "__main__":
    main()
