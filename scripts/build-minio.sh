#!/usr/bin/env bash
# Build the MinIO server and mc client from source (upstream no longer ships
# binaries or images). Output: .local/bin/minio and .local/bin/mc
set -euo pipefail
cd "$(dirname "$0")/.." || exit 1
source scripts/lib.sh

MINIO_TAG="${MINIO_TAG:-RELEASE.2025-10-15T17-29-55Z}"
MC_TAG="${MC_TAG:-RELEASE.2025-08-13T08-35-41Z}"
mkdir -p .local/bin
if [[ -f .local/bin/minio && -f .local/bin/mc && -f .local/bin/mc.sha256 ]]; then
  log "minio and mc already built"; exit 0
fi
docker volume create --label "project=${SLUG}" "${SLUG}-gocache" >/dev/null
MSYS_NO_PATHCONV=1 docker run --rm --label "project=${SLUG}" \
  -v "${SLUG}-gocache:/go" -v "$(pwd_win)/.local/bin:/out" \
  -e CGO_ENABLED=0 -e GOFLAGS=-trimpath "${GO_IMAGE}" bash -euc "
    git clone -q --depth 1 --branch ${MINIO_TAG} https://github.com/minio/minio /src/minio
    git clone -q --depth 1 --branch ${MC_TAG} https://github.com/minio/mc /src/mc
    cd /src/minio && go build -ldflags '-s -w' -o /out/minio .
    cd /src/mc && go build -ldflags '-s -w' -o /out/mc .
  "
( cd .local/bin && for f in minio mc; do sha256sum "$f" | cut -d" " -f1 > "$f.sha256"; done )
log "built: $(ls .local/bin | tr "\n" " ")"
