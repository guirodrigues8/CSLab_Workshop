#!/usr/bin/env bash
set -euo pipefail

CSV="$HOME/csl-research/final_runs/03_threads_ablation/exp3b_ablation_30.csv"
ROUNDS=30
echo "round,variant,total_events" > "$CSV"

~/csl-research/configs/switch-docker.sh ab >/dev/null

run_var() {
  local rnd="$1" var="$2"
  local events
  case "$var" in
    A_base)
      events=$(sudo docker run --rm --network=none csl-bench sysbench threads --threads=4 --time=10 run | awk '/total number of events:/ {print $5}')
      ;;
    A_deep5)
      events=$(sudo docker run --rm --network=none --cgroup-parent=ablate-l1-l2-l3.slice csl-bench sysbench threads --threads=4 --time=10 run | awk '/total number of events:/ {print $5}')
      ;;
    A_nosec)
      events=$(sudo docker run --rm --network=none --security-opt seccomp=unconfined --security-opt apparmor=unconfined csl-bench sysbench threads --threads=4 --time=10 run | awk '/total number of events:/ {print $5}')
      ;;
    E_base)
      events=$(DOCKER_HOST="unix://${XDG_RUNTIME_DIR}/docker.sock" docker run --rm --network=none csl-bench sysbench threads --threads=4 --time=10 run | awk '/total number of events:/ {print $5}')
      ;;
    E_nosec)
      events=$(DOCKER_HOST="unix://${XDG_RUNTIME_DIR}/docker.sock" docker run --rm --network=none --security-opt seccomp=unconfined csl-bench sysbench threads --threads=4 --time=10 run | awk '/total number of events:/ {print $5}')
      ;;
    D_nosec)
      events=$(podman run --rm --network=none --security-opt seccomp=unconfined csl-bench sysbench threads --threads=4 --time=10 run | awk '/total number of events:/ {print $5}')
      ;;
    F_base)
      events=$(sudo podman run --rm --network=none csl-bench sysbench threads --threads=4 --time=10 run | awk '/total number of events:/ {print $5}')
      ;;
  esac

  if [[ "$rnd" -gt 0 ]]; then
    echo "${rnd},${var},${events}" >> "$CSV"
  fi
  echo "Round $rnd/$ROUNDS | Variant $var | events=${events}"
}

VARS=(A_base A_deep5 A_nosec E_base E_nosec D_nosec F_base)
N=${#VARS[@]}

for r in $(seq 0 "$ROUNDS"); do
  for i in $(seq 0 $((N - 1))); do
    idx=$(( (r + i) % N ))
    run_var "$r" "${VARS[$idx]}"
  done
done

python3 - <<'PY'
import pandas as pd, os
df = pd.read_csv(os.path.expanduser("~/csl-research/final_runs/03_threads_ablation/exp3b_ablation_30.csv"))
print("\n=== EXP 3b: CGROUP-DEPTH & SECCOMP ABLATION (30 rounds) ===")
s = df.groupby("variant")["total_events"].agg(["count", "mean", "median", "std"])
s["cv_pct"] = (s["std"] / s["mean"]) * 100
s["vs_A_base_pct"] = ((s["mean"] - s.loc["A_base", "mean"]) / s.loc["A_base", "mean"]) * 100
print(s.loc[["A_base", "A_deep5", "A_nosec", "E_base", "E_nosec", "D_nosec", "F_base"]].round(2))
PY
