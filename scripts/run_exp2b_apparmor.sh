#!/usr/bin/env bash
set -euo pipefail

BIN="$HOME/csl-research/pilots/pilot_d_uidgid_overhead/uid_bench"
OUT="$HOME/csl-research/exp2b_apparmor_30.csv"
~/csl-research/configs/switch-docker.sh ab >/dev/null
echo "round,config,getuid_ns,stat_ns,chown_ns,create_unlink_ns" > "$OUT"

run_one() {
  local round="$1" cfg="$2" extra="$3"
  rm -rf /tmp/exp2_benchdir && mkdir -p /tmp/exp2_benchdir && chmod 0777 /tmp/exp2_benchdir
  local res
  res=$(sudo docker run --rm --network=none $extra \
    -v "${BIN}:/usr/local/bin/uid_bench:ro" \
    -v /tmp/exp2_benchdir:/data \
    csl-bench /usr/local/bin/uid_bench)
  if (( round > 0 )); then
    echo "${round},${cfg},${res}" | tee -a "$OUT"
  else
    echo "  [warm-up] ${cfg}: ${res}"
  fi
}

echo ">>> Warm-up (discarded)..."
run_one 0 A ""
run_one 0 A_unconf "--security-opt apparmor=unconfined"

for r in $(seq 1 30); do
  if (( r % 2 == 1 )); then
    run_one "$r" A ""
    run_one "$r" A_unconf "--security-opt apparmor=unconfined"
  else
    run_one "$r" A_unconf "--security-opt apparmor=unconfined"
    run_one "$r" A ""
  fi
done

echo -e "\n=== EXP 2B APPARMOR ABLATION SUMMARY (30 rounds) ==="
python3 - <<'PY'
import os, numpy as np, pandas as pd
from scipy.stats import mannwhitneyu

df = pd.read_csv(os.path.expanduser("~/csl-research/exp2b_apparmor_30.csv"))
rng = np.random.default_rng(42)

for col in ["getuid_ns", "stat_ns", "chown_ns", "create_unlink_ns"]:
    a = df[df["config"] == "A"][col].to_numpy()
    u = df[df["config"] == "A_unconf"][col].to_numpy()
    diff_ns = u.mean() - a.mean()
    pct = (u.mean() - a.mean()) / a.mean() * 100.0
    a_i = rng.integers(0, len(a), size=(10000, len(a)))
    u_i = rng.integers(0, len(u), size=(10000, len(u)))
    boot = (u[u_i].mean(axis=1) - a[a_i].mean(axis=1)) / a[a_i].mean(axis=1) * 100.0
    lo, hi = np.percentile(boot, [2.5, 97.5])
    _, p = mannwhitneyu(a, u, alternative="two-sided")
    print(f"{col:18s} | A={a.mean():7.1f} (CV {a.std(ddof=1)/a.mean()*100:.2f}%) | "
          f"A_unconf={u.mean():7.1f} (CV {u.std(ddof=1)/u.mean()*100:.2f}%) | "
          f"diff={diff_ns:+6.1f} ns ({pct:+.2f}%, 95% CI [{lo:+.2f}%, {hi:+.2f}%]), p={p:.2e}")
PY
