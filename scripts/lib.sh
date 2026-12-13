# shellcheck shell=bash
# shellcheck disable=SC2034  # settings used by the scripts that source this file
# Shared settings for the scripts. Source it, don't run it.
SLUG="onprem-linux-compute-lab"
COMPOSE_PROJECT="olcl"
GO_IMAGE="golang:1.25-bookworm"
ANSIBLE_IMAGE="olcl-ansible:1.0"
NODE_IMAGE="olcl-node:1.0"
PLAYWRIGHT_IMAGE="mcr.microsoft.com/playwright/python:v1.57.0-noble"
AWS_REGION="ap-southeast-2"
export AWS_PROFILE="deployer"
export MSYS_NO_PATHCONV=1

log() { printf '[%s] %s\n' "$(date -u +%H:%M:%S)" "$*" >&2; }
die() { log "ERROR: $*"; exit 1; }

# Windows-style path of the current dir for Docker bind mounts under Git Bash
pwd_win() { if command -v cygpath >/dev/null; then cygpath -m "$(pwd)"; else pwd; fi; }

# Load .env if present
if [[ -f .env ]]; then set -a; source .env; set +a; fi
