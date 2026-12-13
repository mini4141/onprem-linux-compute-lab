#!/usr/bin/env bash
# Run an Ansible command inside the runner container.
#   scripts/ansible.sh ansible-playbook site.yml [-i inventories/aws/hosts.yml]
# The repo is mounted at /work, the docker socket for the local docker
# connection, and ~/.aws read-only for the SSM connection in the cloud.
set -euo pipefail
cd "$(dirname "$0")/.." || exit 1
source scripts/lib.sh
tty_flag=(); [[ -t 0 && -t 1 ]] && tty_flag=(-t)
exec docker run --rm -i "${tty_flag[@]}" --label "project=${SLUG}" \
  --network host \
  -v "$(pwd_win):/work" -w /work/ansible \
  -v /var/run/docker.sock:/var/run/docker.sock \
  -v "$(cygpath -m "$HOME/.aws" 2>/dev/null || echo "$HOME/.aws"):/root/.aws:ro" \
  -e AWS_PROFILE -e AWS_REGION="${AWS_REGION}" \
  -e MINIO_ROOT_USER -e MINIO_ROOT_PASSWORD -e K3S_TOKEN -e LAB_ADMIN_PASSWORD \
  -e ANSIBLE_CONFIG=/work/ansible/ansible.cfg -e PYTHONWARNINGS=ignore \
  -e ANSIBLE_FORCE_COLOR=0 -e PY_COLORS=0 \
  "${ANSIBLE_IMAGE}" "$@"
