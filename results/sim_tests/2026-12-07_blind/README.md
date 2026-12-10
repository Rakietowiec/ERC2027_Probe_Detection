# Sim flights, 7 Dec 2026: normal layout, then a blind layout

Both flights use model v2 (YOLO), 3.5 m, the unchanged mission `detectProbes_v2` (`./sim.sh live yolo 3.5`), each on a fresh sim.

## Results

| Flight | Probes found | Error per probe (to the Gazebo truth) | Phantoms |
|---|---|---|---|
| Normal layout (`live_normal/`) | 3/3 | 1.2, 3.0, 4.5 cm | 0 |
| Blind layout (`blind/`) | 3/3 | 1.1, 2.2, 3.8 cm | 0 |
| Second blind layout (`blind2_failsafe/`), PX4 lost the offboard signal in flight | 2/3 | 1.1, 4.5 cm | 0 |

## What "blind" means here

The question was whether the sim mission really finds the probes, or just reports where they were known to be.
1. **Random placement.** After the sim started, `blind_place.sh` moved probe_1..3 in Gazebo (`gz service .../set_pose`) to
   random spots: East -2.2..2.2 m, North -1.6..1.6 m, at least 0.7 m from the marker and 1 m apart, random heading. The
   random numbers come from the operating system's generator (`secrets.SystemRandom`).
2. **Positions kept hidden.** The script saved the true poses read back from Gazebo (`blind/gz_poses.txt`). It printed only
   that each probe had moved and a checksum (`blind/truth.sha256`), never the coordinates. Nobody running or scoring the
   test saw where the probes were.
3. **Answer locked before the truth was opened.** The mission flew its usual fixed waypoints (0, +1.5, -1.5, 0 m East) and
   reported three positions. Their checksums (`blind/result.sha256`) were recorded before the truth file was opened.
4. **Scoring.** `blind_reveal.sh` re-checked both checksums, then scored the saved frames and positions against the hidden
   truth with `matlab/probes_v2/eval/annotate_run.m` (`blind/summary.txt`, `blind/map.png`, `blind/detections.csv`).

The reported positions moved with the probes:
- **Against the new hidden spots:** errors of 1-4 cm.
- **Against the old default spots:** errors of 41-91 cm. This is `blind/proof.log`, which `sim.sh` scored automatically against
  `data/flyover1`.
- **Waypoints:** the same in both flights.

Separately from this test, the code shows that the mission reads only the camera image, the camera's settings and the
drone's own telemetry (see `README.md`).

## Limits
- One blind layout, one flight. It is the simulator with clean, ideal probes, not real photos.
- One probe (E -1.58 m) landed 8 cm outside the 20-cell ERC sector map, because the random area (+-2.2 m East) was wider than
  the map (+-1.5 m). Its position is correct, and its sector is blank because `probeSector` returns '' off the map.
- `./sim.sh live` now reads where Gazebo has the probes after the flight and scores against that (`<run>/truth/gz_poses.txt`),
  so moved probes are scored without `blind_reveal.sh`. The first blind flight was scored before this change, with `blind_reveal.sh`.
- `blind_reveal.sh` is kept as run: the folder names inside it are the ones from this test.

## Second blind flight (`blind2_failsafe/`): 2 of 3, because PX4 lost the offboard signal
This was the first test of `sim.sh` reading the truth itself, so the probes were moved again to new hidden random spots
(`blind_place.sh`, checksum `bfe6b7cd...`). `sim.sh` scored the two probes it reported against the new spots on its own:
1.1 and 4.5 cm.

The third probe (East +1.23, North -0.69) was missed. The detector was not the cause:
- **The drone flew low.** Soon after takeoff, PX4 failsafed three times with "No offboard signal - No manual control input" and
  started to return and land (`px4_failsafe_excerpt.txt`). The go-to commands still reported success. The marker-based height in
  the frames was 1.7-2.4 m instead of 3.5 m. (The battery was at 100 %; the "battery warning" lines in the PX4 log are only the
  alarm tone PX4 plays for any failsafe.)
- **The marker dropped out of view.** At that height the two side waypoints (East +1.5 and -1.5) no longer saw marker 101.
- **YOLO still saw the probe.** It boxed the missed probe in all 3 frames from the East +1.5 waypoint (`annot_v2_02_1.png`, conf
  0.87). Without the marker, the mission cannot turn a box into a position.
- **The laptop was heavily loaded.** The load average was 13, from the sim, QGroundControl and MATLAB. It is the likely reason
  the offboard commands were late, but not confirmed. A later flight with QGroundControl open failsafed the same way; the drone
  handler's log shows PX4 dropping from Offboard to Return to launch just after takeoff and on the way to E +1.5.

**What this shows about the mission:** it needs marker 101 in the frame to place anything. It also did not check PX4's flight
mode or the height it actually reached. Since this run, `detectProbes_v2` reads the mode and height at each waypoint. It prints
a WARNING for any waypoint not flown in Offboard within 0.5 m of the planned height, and returns them as `flight`.

## Test of the new warnings (`warning_check_mission.log`)
This was a normal-layout flight with the new checks. PX4 dropped to Return to launch once during the scan, and waypoints 3 and 4
were flown at 2.6 m. The mission printed a WARNING for each, and still found 3/3 (errors 1.8-4.5 cm). A drop during takeoff,
before the scan starts, is not counted.
