#!/usr/bin/env bash
# Capture proof for a phase.
#   scripts/capture-proof.sh phase1   local lab: screenshots (logs come from test-all.sh)
#   scripts/capture-proof.sh phase2   cloud: screenshots through SSM port forwarding,
#                                     smoke tests, drill, resources.txt
set -euo pipefail
cd "$(dirname "$0")/.." || exit 1
source scripts/lib.sh
phase="${1:?usage: capture-proof.sh phase1|phase2}"

shoot() {  # shoot <out-dir> <prefix> <docker network args...> -- <jenkins> <grafana> <prom>
  local out=$1 prefix=$2; shift 2
  local net=(); while [[ $1 != -- ]]; do net+=("$1"); shift; done; shift
  mkdir -p "$out"
  docker run --rm --label "project=${SLUG}" "${net[@]}" -v "$(pwd_win):/work" -w /work \
    "${PLAYWRIGHT_IMAGE}" bash -c 'pip install -q --break-system-packages playwright==1.57.0 2>/dev/null && python3 scripts/screenshots.py "$@"' _ "$out" "$prefix" "$@"
}

case "$phase" in
  phase1)
    shoot proof/phase1-local/screenshots "" --network olcl_lab -- \
      http://172.30.9.11:8080 http://172.30.9.14:3000 http://172.30.9.14:9090
    ;;
  phase2)
    source scripts/cloud.sh
    out=proof/phase2-cloud; mkdir -p "$out/logs" "$out/screenshots" "$out/tests"
    tunnel_up
    shoot "$out/screenshots" "cloud-" --network container:olcl-tunnel -- \
      http://127.0.0.1:18080 http://127.0.0.1:13000 http://127.0.0.1:19090
    tunnel_down
    ;;
  *) die "unknown phase $phase" ;;
esac
log "proof captured for $phase"
