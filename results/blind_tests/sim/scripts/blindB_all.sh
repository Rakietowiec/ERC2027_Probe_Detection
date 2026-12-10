#!/bin/bash
# Blind layouts L1-L3, one after another; no one looks at the truth until scoreB.py.
S=$(cd "$(dirname "$0")" && pwd); R=$(cd "$S/../../../.." && pwd)
for N in 1 2 3; do
  echo "== L$N $(date +%T)"
  cd "$R" && ./sim.sh stop > /dev/null 2>&1; ./sim.sh start 2>&1 | tail -1
  bash "$S/blindB_place.sh" $N
  bash "$S/blindB_fly.sh" $N
  echo "== L$N done $(date +%T)"
done
cd "$R" && ./sim.sh stop > /dev/null 2>&1; echo "== ALL DONE $(date +%T)"
