#!/usr/bin/env bash
# Stop and remove the local machines and their volumes.
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/lib.sh
docker compose -p "${COMPOSE_PROJECT}" down -v --remove-orphans
