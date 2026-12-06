#!/usr/bin/env bash
set -euo pipefail

CSV="$HOME/csl-research/final_runs/04_victim_impact/exp4_victim_30.csv"
ROUNDS=30
echo "round,config,base_eps,atk_eps,drop_pct" > "$CSV"

run_one() {
  local rnd="$1" cfg="$2"
  local extra=""
  local cmd=()

  case "$cfg" in
    A) ~/csl-research/configs/switch-docker.sh ab >/dev/null; cmd=(sudo docker) ;;
    B) ~/csl-research/configs/switch-docker.sh ab >/dev/null; cmd=(sudo docker); extra="--cap-drop=ALL" ;;
    C) ~/csl-research/configs/switch-docker.sh c  >/dev/null; cmd=(sudo docker) ;;
    D) cmd=(podman) ;;
    E) cmd=(env "DOCKER_HOST=unix://${XDG_RUNTIME_DIR}/docker.sock" docker) ;;
    F) cmd=(sudo podman) ;;
    G) cmd=(sudo podman); extra="--cap-drop=ALL" ;;
    H) cmd=(sudo podman); extra="--userns=auto" ;;
  esac

  "${cmd[@]}" rm -f exp4_atk >/dev/null 2>&1 || true

  # 1. Baseline (victim alone)
  local base_eps
  base_eps=$("${cmd[@]}" run --rm --network=none $extra csl-bench \
    sysbench cpu --threads=1 --time=10 run | awk '/events per second:/ {print $4}')

  # 2. Under attack (capped attacker + co-located victim)
  "${cmd[@]}" run -d --name exp4_atk --network=none $extra \
    --cpus 3 --memory 512m --pids-limit 200 csl-bench \
    stress-ng --temp-path /tmp --cpu 3 --vm 1 --vm-bytes 256M --timeout 15s >/dev/null
  sleep 1

  local atk_eps
  atk_eps=$("${cmd[@]}" run --rm --network=none $extra csl-bench \
    sysbench cpu --threads=1 --time=10 run | awk '/events per second:/ {print $4}')

  "${cmd[@]}" rm -f exp4_atk >/dev/null 2>&1 || true

  local drop
  drop=$(awk -v b="$base_eps" -v a="$atk_eps" 'BEGIN {printf "%.2f", ((a - b) / b) * 100}')

  if [[ "$rnd" -gt 0 ]]; then
    echo "${rnd},${cfg},${base_eps},${atk_eps},${drop}" >> "$CSV"
  fi
  echo "Round $rnd/$ROUNDS | Config $cfg | base=${base_eps} atk=${atk_eps} drop=${drop}%"
}

CFGS=(A B C D E F G H)
N=${#CFGS[@]}

for r in $(seq 0 "$ROUNDS"); do
  for i in $(seq 0 $((N - 1))); do
    idx=$(( (r + i) % N ))
    run_one "$r" "${CFGS[$idx]}"
  done
done

~/csl-research/configs/switch-docker.sh ab >/dev/null

python3 - <<'PY'
import pandas as pd, os
df = pd.read_csv(os.path.expanduser("~/csl-research/final_runs/04_victim_impact/exp4_victim_30.csv"))
print("\n=== EXP 4: CO-LOCATED VICTIM IMPACT (30 rounds) ===")
g = df.groupby("config")
out = pd.DataFrame({
    "count": g["base_eps"].count(),
    "base_mean": g["base_eps"].mean(),
    "base_cv%": (g["base_eps"].std() / g["base_eps"].mean()) * 100,
    "atk_mean": g["atk_eps"].mean(),
    "atk_cv%": (g["atk_eps"].std() / g["atk_eps"].mean()) * 100,
    "drop_mean%": g["drop_pct"].mean(),
    "drop_med%": g["drop_pct"].median(),
})
print(out.round(2))
PY
