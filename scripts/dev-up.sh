#!/usr/bin/env bash
# Start the four local "machines" and configure them with Ansible.
# Output of the Ansible run goes to .local/logs/ansible-apply.txt
set -euo pipefail
cd "$(dirname "$0")/.." || exit 1
source scripts/lib.sh

if [[ ! -f .env ]]; then
  log "generating .env with random secrets"
  rnd() { head -c 24 /dev/urandom | base64 | tr -dc 'A-Za-z0-9' | head -c 20; }
  { echo "MINIO_ROOT_USER=olcladmin"; echo "MINIO_ROOT_PASSWORD=$(rnd)"; echo "K3S_TOKEN=$(rnd)"; echo "LAB_ADMIN_PASSWORD=$(rnd)"; } > .env
  set -a; source .env; set +a
fi

./scripts/build-minio.sh
docker image inspect "${NODE_IMAGE}" >/dev/null 2>&1 || docker build -q --label "project=${SLUG}" -t "${NODE_IMAGE}" docker/node
docker image inspect "${ANSIBLE_IMAGE}" >/dev/null 2>&1 || docker build -q --label "project=${SLUG}" -t "${ANSIBLE_IMAGE}" docker/ansible

log "starting node1..node4"
docker compose -p "${COMPOSE_PROJECT}" up -d
for n in 1 2 3 4; do
  until docker exec "olcl-node$n" systemctl is-system-running 2>/dev/null | grep -qE 'running|degraded'; do sleep 2; done
done

mkdir -p .local/logs
log "ansible-playbook site.yml (log: .local/logs/ansible-apply.txt)"
./scripts/ansible.sh ansible-playbook site.yml 2>&1 | tee .local/logs/ansible-apply.txt
[[ ${PIPESTATUS[0]} -eq 0 ]] || die "ansible failed"
./scripts/seed.sh
log "lab is up: Jenkins http://127.0.0.1:19080  Grafana http://127.0.0.1:19300  Prometheus http://127.0.0.1:19090"
