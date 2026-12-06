#!/usr/bin/env bash
set -euo pipefail

case "${1:-}" in
  ab)
    echo '{}' | sudo tee /etc/docker/daemon.json >/dev/null
    sudo systemctl reset-failed docker.service; sudo systemctl restart docker
    echo "Rootful Docker switched to Config A/B (standard, no userns-remap)."
    ;;
  c)
    echo '{"userns-remap": "default"}' | sudo tee /etc/docker/daemon.json >/dev/null
    sudo systemctl reset-failed docker.service; sudo systemctl restart docker
    echo "Rootful Docker switched to Config C (userns-remap enabled)."
    ;;
  *)
    echo "Usage: $0 {ab|c}"
    exit 1
    ;;
esac

sudo docker info --format 'Active Security Options: {{.SecurityOptions}}'
