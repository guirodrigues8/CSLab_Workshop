#!/usr/bin/env bash
set -euo pipefail

BIN="/tmp/uid_bench"
CSV="$HOME/csl-research/final_runs/02_uid_bench/exp2_uidbench_30.csv"
BENCHDIR="/tmp/exp2_benchdir"
ROUNDS=30

echo "round,config,getuid_ns,stat_ns,chown_ns,create_unlink_ns" > "$CSV"

run_cfg() {
  local rnd="$1" cfg="$2"
  local out

  sudo rm -rf "$BENCHDIR"
  mkdir -p "$BENCHDIR"
  chmod 777 "$BENCHDIR"

  case "$cfg" in
    A)
      ~/csl-research/configs/switch-docker.sh ab >/dev/null
      out=$(sudo docker run --rm --network=none -v "$BIN":/usr/local/bin/uid_bench:ro -v "$BENCHDIR":/data csl-bench /usr/local/bin/uid_bench)
      ;;
    B)
      ~/csl-research/configs/switch-docker.sh ab >/dev/null
      out=$(sudo docker run --rm --network=none --cap-drop=ALL -v "$BIN":/usr/local/bin/uid_bench:ro -v "$BENCHDIR":/data csl-bench /usr/local/bin/uid_bench)
      ;;
    C)
      ~/csl-research/configs/switch-docker.sh c >/dev/null
      out=$(sudo docker run --rm --network=none -v "$BIN":/usr/local/bin/uid_bench:ro -v "$BENCHDIR":/data csl-bench /usr/local/bin/uid_bench)
      ~/csl-research/configs/switch-docker.sh ab >/dev/null
      ;;
    D)
      out=$(podman run --rm --network=none -v "$BIN":/usr/local/bin/uid_bench:ro -v "$BENCHDIR":/data csl-bench /usr/local/bin/uid_bench)
      ;;
    E)
      out=$(DOCKER_HOST="unix://${XDG_RUNTIME_DIR}/docker.sock" docker run --rm --network=none -v "$BIN":/usr/local/bin/uid_bench:ro -v "$BENCHDIR":/data csl-bench /usr/local/bin/uid_bench)
      ;;
    F)
      out=$(sudo podman run --rm --network=none -v "$BIN":/usr/local/bin/uid_bench:ro -v "$BENCHDIR":/data csl-bench /usr/local/bin/uid_bench)
      ;;
    G)
      out=$(sudo podman run --rm --network=none --cap-drop=ALL -v "$BIN":/usr/local/bin/uid_bench:ro -v "$BENCHDIR":/data csl-bench /usr/local/bin/uid_bench)
      ;;
    H)
      out=$(sudo podman run --rm --network=none --userns=auto -v "$BIN":/usr/local/bin/uid_bench:ro -v "$BENCHDIR":/data csl-bench /usr/local/bin/uid_bench)
      ;;
  esac

  if [[ "$rnd" -gt 0 ]]; then
    echo "${rnd},${cfg},${out}" >> "$CSV"
  fi
  echo "Round $rnd | Config $cfg | ${out}"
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
df = pd.read_csv(os.path.expanduser("~/csl-research/final_runs/02_uid_bench/exp2_uidbench_30.csv"))
for col in ["getuid_ns", "stat_ns", "chown_ns", "create_unlink_ns"]:
    print(f"\n=== {col} (30 rounds) ===")
    s = df.groupby("config")[col].agg(["count", "mean", "median", "std"])
    s["cv_pct"] = (s["std"] / s["mean"]) * 100
    s["vs_A_pct"] = ((s["mean"] - s.loc["A", "mean"]) / s.loc["A", "mean"]) * 100
    print(s.round(2))
PY
