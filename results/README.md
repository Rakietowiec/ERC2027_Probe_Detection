# results/

| Folder | What |
|---|---|
| `detector_v2/` | The model in use: training, model choice, and the final test record (`TEST.md`) |
| `detector_v2/evidence/` | Per-photo results behind the detector numbers, the scale test, the training environment |
| `detector_v1/` | The first model, used to draft boxes on the recovered frames |
| `v1_vs_v2/` | Last year's mission code (`detectProbes_v1`) against `detectProbes_v2` on the recorded sim flyover `data/flyover1`: figure, full scoring log, MATLAB results. Summary in `matlab/probes_v2/README.md` |
| `sim_tests/` | The detector in the Gazebo sim (`./sim.sh`): recorded flyover, live flights at 2.5, 3.5 and 5 m, the 7 Dec blind test |
| `blind_tests/` | 9 Dec blind tests: last year's colour detector and ours on the same shuffled test photos; our mission and last year's code on 3 hidden sim layouts |
