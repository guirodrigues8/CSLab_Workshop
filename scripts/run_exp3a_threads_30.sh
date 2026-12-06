#!/usr/bin/env bash
set -euo pipefail

CSV="$HOME/csl-research/final_runs/03_threads_ablation/exp3a_threads_30.csv"
ROUNDS=30
echo "round,config,total_events" > "$CSV"

run_cfg() {
  local rnd="$1" cfg="$2"
  local events
  case "$cfg" in
    A)
      ~/csl-research/configs/switch-docker.sh ab >/dev/null
      events=$(sudo docker run --rm --network=none csl-bench sysbench threads --threads=4 --time=10 run | awk '/total number of events:/ {print $5}')
      ;;
    B)
      ~/csl-research/configs/switch-docker.sh ab >/dev/null
      events=$(sudo docker run --rm --network=none --cap-drop=ALL csl-bench sysbench threads --threads=4 --time=10 run | awk '/total number of events:/ {print $5}')
      ;;
    C)
      ~/csl-research/configs/switch-docker.sh c >/dev/null
      events=$(sudo docker run --rm --network=none csl-bench sysbench threads --threads=4 --time=10 run | awk '/total number of events:/ {print $5}')
      ~/csl-research/configs/switch-docker.sh ab >/dev/null
      ;;
    D)
      events=$(podman run --rm --network=none csl-bench sysbench threads --threads=4 --time=10 run | awk '/total number of events:/ {print $5}')
      ;;
    E)
      events=$(DOCKER_HOST="unix://${XDG_RUNTIME_DIR}/docker.sock" docker run --rm --network=none csl-bench sysbench threads --threads=4 --time=10 run | awk '/total number of events:/ {print $5}')
      ;;
    F)
      events=$(sudo podman run --rm --network=none csl-bench sysbench threads --threads=4 --time=10 run | awk '/total number of events:/ {print $5}')
      ;;
    G)
      events=$(sudo podman run --rm --network=none --cap-drop=ALL csl-bench sysbench threads --threads=4 --time=10 run | awk '/total number of events:/ {print $5}')
      ;;
    H)
      events=$(sudo podman run --rm --network=none --userns=auto csl-bench sysbench threads --threads=4 --time=10 run | awk '/total number of events:/ {print $5}')
      ;;
  esac

  if [[ "$rnd" -gt 0 ]]; then
    echo "${rnd},${cfg},${events}" >> "$CSV"
  fi
  echo "Round $rnd/$ROUNDS | Config $cfg | events=${events}"
}

CFGS=(A B C D E F G H)
N=${#CFGS[@]}

for r in $(seq 0 "$ROUNDS"); do
  for i in $(seq 0 $((N - 1))); do
    idx=$(( (r + i) % N ))
    run_cfg "$r" "${CFGS[$idx]}"
  done
done

~/csl-research/configs/switch-docker.sh ab >/dev/null

python3 - <<'PY'
import pandas as pd, os
df = pd.read_csv(os.path.expanduser("~/csl-research/final_runs/03_threads_ablation/exp3a_threads_30.csv"))
print("\n=== EXP 3a: SYSBENCH THREADS (30 rounds) ===")
s = df.groupby("config")["total_events"].agg(["count", "mean", "median", "std"])
s["cv_pct"] = (s["std"] / s["mean"]) * 100
s["vs_A_pct"] = ((s["mean"] - s.loc["A", "mean"]) / s.loc["A", "mean"]) * 100
print(s.round(2))
PY
