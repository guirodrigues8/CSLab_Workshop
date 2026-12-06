#!/usr/bin/env bash
set -euo pipefail

OUT="$HOME/csl-research/final_runs/05_limits_failures/exp5_limits_FGH.txt"
: > "$OUT"

run_limits() {
  local cfg="$1" extra="$2"
  echo "================ LIMITS: CONFIG $cfg ================" | tee -a "$OUT"

  # A1: CPU limit (10s, 4 workers, capped at 1 CPU)
  sudo podman rm -f lim_test >/dev/null 2>&1 || true
  sudo podman run -d --name lim_test --network=none $extra --cpus 1 --memory 256m --pids-limit 100 csl-bench sleep infinity >/dev/null
  local pid cg
  pid=$(sudo podman inspect --format '{{.State.Pid}}' lim_test)
  cg="/sys/fs/cgroup$(awk -F: '{print $3}' /proc/$pid/cgroup)"
  sudo podman exec lim_test stress-ng --temp-path /tmp --cpu 4 --timeout 10s >/dev/null 2>&1
  echo "[CPU 10s] $(grep -E 'usage_usec|nr_throttled|throttled_usec' "$cg/cpu.stat" | tr '\n' ' ')" | tee -a "$OUT"
  sudo podman rm -f lim_test >/dev/null

  # A2: Memory limit (15s, 512M alloc, capped at 256m)
  sudo podman run -d --name lim_test --network=none $extra --cpus 1 --memory 256m --pids-limit 100 csl-bench sleep infinity >/dev/null
  pid=$(sudo podman inspect --format '{{.State.Pid}}' lim_test)
  cg="/sys/fs/cgroup$(awk -F: '{print $3}' /proc/$pid/cgroup)"
  sudo podman exec lim_test stress-ng --temp-path /tmp --vm 2 --vm-bytes 512M --timeout 15s >/dev/null 2>&1 || true
  echo "[MEM 15s] $(grep -E 'oom_kill|max' "$cg/memory.events" | tr '\n' ' ')" | tee -a "$OUT"
  sudo podman rm -f lim_test >/dev/null

  # A3: Fork bomb (5s, capped at 100 PIDs)
  sudo podman run -d --name lim_test --network=none $extra --cpus 1 --memory 256m --pids-limit 100 csl-bench sleep infinity >/dev/null
  pid=$(sudo podman inspect --format '{{.State.Pid}}' lim_test)
  cg="/sys/fs/cgroup$(awk -F: '{print $3}' /proc/$pid/cgroup)"
  sudo podman exec -d lim_test bash -c ':(){ :|:& };:'
  sleep 5
  echo "[PIDS 5s] current=$(cat "$cg/pids.current") max=$(cat "$cg/pids.max") events=$(cat "$cg/pids.events" | tr '\n' ' ')" | tee -a "$OUT"
  sudo podman rm -f lim_test >/dev/null
}

run_limits F ""
run_limits G "--cap-drop=ALL"
run_limits H "--userns=auto"

echo -e "\n================ UNCAPPED FORK BOMB: CONFIG F ================" | tee -a "$OUT"
base_procs=$(ps -e --no-headers | wc -l)
echo "Baseline host_procs: $base_procs" | tee -a "$OUT"
sudo podman rm -f fb_f >/dev/null 2>&1 || true
sudo podman run -d --name fb_f --network=none csl-bench sleep infinity >/dev/null
pid=$(sudo podman inspect --format '{{.State.Pid}}' fb_f)
cg="/sys/fs/cgroup$(awk -F: '{print $3}' /proc/$pid/cgroup)"
echo "Cgroup: $cg (pids.max=$(cat "$cg/pids.max"))" | tee -a "$OUT"

t0=$(date +%s%3N)
sudo podman exec -d fb_f bash -c ':(){ :|:& };:'
for i in $(seq 1 25); do
  now=$(date +%s%3N)
  dt=$((now - t0))
  cpids=$(cat "$cg/pids.current" 2>/dev/null || echo N/A)
  hprocs=$(ps -e --no-headers | wc -l)
  echo "t+${dt}ms | cgroup_pids=${cpids} | host_procs=${hprocs}" | tee -a "$OUT"
  sleep 0.1
done
echo "pids.events: $(cat "$cg/pids.events" | tr '\n' ' ')" | tee -a "$OUT"
echo "memory.events: $(grep oom_kill "$cg/memory.events")" | tee -a "$OUT"
sudo podman rm -f fb_f >/dev/null
sleep 1
echo "Post-cleanup host_procs: $(ps -e --no-headers | wc -l) (baseline was $base_procs)" | tee -a "$OUT"
