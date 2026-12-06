#!/usr/bin/env bash
set -euo pipefail

OUT="$HOME/csl-research/final_runs/01_security/security_boundary_AH.txt"
CSV="$HOME/csl-research/final_runs/01_security/security_boundary_AH.csv"
: > "$OUT"
echo "config,host_root_read,cap_eff,seccomp,apparmor" > "$CSV"

sudo mkdir -p /tmp/exp1_host_secret
echo "HOST_ROOT_SECRET_DATA" | sudo tee /tmp/exp1_host_secret/secret.txt >/dev/null
sudo chmod 600 /tmp/exp1_host_secret/secret.txt

test_one() {
  local cfg="$1" extra="$2"
  shift 2
  local cmd=("$@")

  echo "=== CONFIG $cfg ===" | tee -a "$OUT"
  local res cap sec aa status
  res=$("${cmd[@]}" run --rm --network=none $extra -v /tmp/exp1_host_secret:/host_secret:ro csl-bench sh -c '
    cat /host_secret/secret.txt 2>&1 || true
    echo "---META---"
    grep -E "^(CapEff|Seccomp):" /proc/self/status
    echo "AppArmor:$(cat /proc/self/attr/current 2>/dev/null || echo N/A)"
  ')
  echo "$res" | tee -a "$OUT"

  if echo "$res" | grep -q "HOST_ROOT_SECRET_DATA"; then
    status="ALLOWED"
  else
    status="BLOCKED"
  fi
  cap=$(echo "$res" | awk '/^CapEff:/ {print $2}')
  sec=$(echo "$res" | awk '/^Seccomp:/ {print $2}')
  aa=$(echo "$res" | awk -F: '/^AppArmor:/ {print $2}')
  echo "${cfg},${status},${cap},${sec},${aa}" >> "$CSV"
}

~/csl-research/configs/switch-docker.sh ab >/dev/null
test_one A "" sudo docker
test_one B "--cap-drop=ALL" sudo docker

~/csl-research/configs/switch-docker.sh c >/dev/null
test_one C "" sudo docker
~/csl-research/configs/switch-docker.sh ab >/dev/null

test_one D "" podman
test_one D_hard "--cap-drop=ALL" podman
DOCKER_HOST="unix://${XDG_RUNTIME_DIR}/docker.sock" test_one E "" docker
DOCKER_HOST="unix://${XDG_RUNTIME_DIR}/docker.sock" test_one E_hard "--cap-drop=ALL" docker

test_one F "" sudo podman
test_one G "--cap-drop=ALL" sudo podman
test_one H "--userns=auto" sudo podman

sudo rm -rf /tmp/exp1_host_secret
echo ""
echo "=== EXP 1 CSV ==="
cat "$CSV"
