#!/usr/bin/env bash
set -euo pipefail

OUT="$HOME/csl-research/pilots/pilot_c_failure_modes/c2_diagnose_ADE.txt"
: > "$OUT"

run_bomb() {
  local cfg="$1"
  shift
  local cmd=("$@")

  echo "========================================" | tee -a "$OUT"
  echo "=== C2 UNLIMITED FORK BOMB: CONFIG $cfg ===" | tee -a "$OUT"
  echo "========================================" | tee -a "$OUT"

  "${cmd[@]}" rm -f "bomb_${cfg}" >/dev/null 2>&1 || true
  local base_procs
  base_procs=$(ps -e --no-headers | wc -l)
  echo "Baseline host_procs: $base_procs" | tee -a "$OUT"

  "${cmd[@]}" run -d --name "bomb_${cfg}" csl-bench sleep infinity >/dev/null
  local pid cg
  pid=$("${cmd[@]}" inspect --format '{{.State.Pid}}' "bomb_${cfg}")
  cg="/sys/fs/cgroup$(awk -F: '{print $3}' /proc/$pid/cgroup)"
  echo "Cgroup: $cg (pids.max=$(cat "$cg/pids.max"))" | tee -a "$OUT"

  # Detonate fork bomb
  local t0
  t0=$(date +%s%3N)
  "${cmd[@]}" exec -d "bomb_${cfg}" bash -c ':(){ :|:& };:'

  # Fast sampling: 50 samples at 100 ms (~5s) to catch time-to-plateau
  for i in $(seq 1 50); do
    local now dt c_pids h_pids
    now=$(date +%s%3N)
    dt=$((now - t0))
    c_pids=$(cat "$cg/pids.current" 2>/dev/null || echo "N/A")
    h_pids=$(ps -e --no-headers | wc -l)
    echo "t+${dt}ms | cgroup_pids=${c_pids} | host_procs=${h_pids}" | tee -a "$OUT"
    sleep 0.1
  done

  echo "--- End-of-run cgroup counters ---" | tee -a "$OUT"
  echo "pids.events: $(tr '\n' ' ' < "$cg/pids.events" 2>/dev/null || echo N/A)" | tee -a "$OUT"
  echo "memory.peak: $(cat "$cg/memory.peak" 2>/dev/null || echo N/A)" | tee -a "$OUT"
  echo "memory.events: $(tr '\n' ' ' < "$cg/memory.events" 2>/dev/null || echo N/A)" | tee -a "$OUT"
  echo "PSI cpu: $(head -n 1 /proc/pressure/cpu)" | tee -a "$OUT"

  "${cmd[@]}" rm -f "bomb_${cfg}" >/dev/null 2>&1 || true
  sleep 2
  local after_procs
  after_procs=$(ps -e --no-headers | wc -l)
  echo "Post-cleanup host_procs: $after_procs (baseline was $base_procs)" | tee -a "$OUT"
  echo "" | tee -a "$OUT"
}

~/csl-research/configs/switch-docker.sh ab >/dev/null
run_bomb A sudo docker
run_bomb D podman
DOCKER_HOST="unix://${XDG_RUNTIME_DIR}/docker.sock" run_bomb E docker

echo "=== RECENT KERNEL OOM MESSAGES (dmesg) ===" | tee -a "$OUT"
sudo dmesg -T | grep -iE "oom|killed process|cgroup" | tail -n 20 | tee -a "$OUT" || true
