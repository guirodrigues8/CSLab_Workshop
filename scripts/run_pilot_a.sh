#!/usr/bin/env bash
set -euo pipefail

CFG="${1:-}"
OUT="$HOME/csl-research/pilots/pilot_a_resource_limits/config_${CFG}.txt"
EXTRA_FLAGS=""

case "$CFG" in
  B)
    ~/csl-research/configs/switch-docker.sh ab
    CMD=(sudo docker)
    EXTRA_FLAGS="--cap-drop=ALL"
    ;;
  C)
    ~/csl-research/configs/switch-docker.sh c
    CMD=(sudo docker)
    ;;
  D)
    CMD=(podman)
    ;;
  E)
    export DOCKER_HOST="unix://${XDG_RUNTIME_DIR}/docker.sock"
    CMD=(docker)
    ;;
  *)
    echo "Usage: $0 {B|C|D|E}"
    exit 1
    ;;
esac

get_cgroup() {
  local pid
  pid=$("${CMD[@]}" inspect --format '{{.State.Pid}}' victim)
  echo "/sys/fs/cgroup$(awk -F: '{print $3}' /proc/$pid/cgroup)"
}

# Clean up any leftover container
"${CMD[@]}" rm -f victim >/dev/null 2>&1 || true

# --- TEST A1: CPU ---
"${CMD[@]}" run -d --name victim $EXTRA_FLAGS --pids-limit 100 --memory 256m --cpus 1 csl-bench sleep infinity >/dev/null
CGROUP=$(get_cgroup)
echo "=== CONFIG ${CFG}: TEST A1 (CPU) ===" | tee "$OUT"
echo "Cgroup: $CGROUP" | tee -a "$OUT"
"${CMD[@]}" exec victim stress-ng --cpu 4 --timeout 30s
grep -E "usage_usec|nr_throttled|throttled_usec" "$CGROUP/cpu.stat" | tee -a "$OUT"
uptime | tee -a "$OUT"
"${CMD[@]}" rm -f victim >/dev/null

# --- TEST A2: MEMORY ---
"${CMD[@]}" run -d --name victim $EXTRA_FLAGS --pids-limit 100 --memory 256m --cpus 1 csl-bench sleep infinity >/dev/null
CGROUP=$(get_cgroup)
echo -e "\n=== CONFIG ${CFG}: TEST A2 (MEMORY) ===" | tee -a "$OUT"
"${CMD[@]}" exec victim stress-ng --vm 2 --vm-bytes 512M --timeout 30s || true
echo "memory.current: $(cat "$CGROUP/memory.current")" | tee -a "$OUT"
cat "$CGROUP/memory.events" | tee -a "$OUT"
uptime | tee -a "$OUT"
"${CMD[@]}" rm -f victim >/dev/null

# --- TEST A3: FORK BOMB ---
"${CMD[@]}" run -d --name victim $EXTRA_FLAGS --pids-limit 100 --memory 256m --cpus 1 csl-bench sleep infinity >/dev/null
CGROUP=$(get_cgroup)
echo -e "\n=== CONFIG ${CFG}: TEST A3 (FORK BOMB) ===" | tee -a "$OUT"
"${CMD[@]}" exec -d victim bash -c ':(){ :|:& };:'
sleep 5
echo "pids.current: $(cat "$CGROUP/pids.current")" | tee -a "$OUT"
echo "pids.max: $(cat "$CGROUP/pids.max")" | tee -a "$OUT"
cat "$CGROUP/pids.events" | tee -a "$OUT"
uptime | tee -a "$OUT"
{ time ls / >/dev/null; } 2>&1 | tee -a "$OUT"
"${CMD[@]}" rm -f victim >/dev/null

# Switch rootful Docker back to A/B if we just ran C
if [[ "$CFG" == "C" ]]; then
  ~/csl-research/configs/switch-docker.sh ab
fi

echo -e "\nDone! Saved to $OUT"
