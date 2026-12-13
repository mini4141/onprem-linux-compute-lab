#!/usr/bin/env bash
# Every local test layer. Reports go to proof/phase1-local/tests/ (or $TEST_OUT).
#   static: terraform fmt/validate, ansible-lint, helm lint, python unit tests
#   role:   Molecule for the base and slurm roles
#   lab:    smoke tests (Slurm array, Jenkins build, k3s/Helm, MinIO), second
#           Ansible run with zero changes, node failure drill
# SKIP_MOLECULE=1 / SKIP_LAB=1 skip the slow layers.
set -uo pipefail
cd "$(dirname "$0")/.."
source scripts/lib.sh
ROOT=$(pwd)
OUT="$ROOT/${TEST_OUT:-proof/phase1-local/tests}"; LOGS="$ROOT/${LOG_OUT:-proof/phase1-local/logs}"
mkdir -p "$OUT" "$LOGS"
declare -A result
run() {  # run <name> <command...>
  local name=$1; shift
  log "== $name"
  if "$@" > "$OUT/$name.log" 2>&1; then result[$name]=PASS; else result[$name]=FAIL; fi
  log "   ${result[$name]} ($OUT/$name.log)"
}

tf_validate() { ( cd infra && terraform fmt -check -recursive && terraform init -backend=false -input=false >/dev/null && terraform validate ); }
run terraform-validate tf_validate
run ansible-lint ./scripts/ansible.sh ansible-lint
run helm-lint docker run --rm --label "project=${SLUG}" -v "$(pwd_win)/charts:/charts" alpine/helm:3.19.0 lint /charts/hello
run python-unit python -m unittest discover -s tests -v

if [[ "${SKIP_MOLECULE:-0}" != 1 ]]; then
  for role in base slurm; do
    run "molecule-$role" docker run --rm --label "project=${SLUG}" -v "$(pwd_win):/work" -w "/work/ansible/roles/$role" \
      -v /var/run/docker.sock:/var/run/docker.sock -e ANSIBLE_CONFIG=/work/ansible/ansible.cfg -e PYTHONWARNINGS=ignore \
      "${ANSIBLE_IMAGE}" molecule test
  done
fi

if [[ "${SKIP_LAB:-0}" != 1 ]]; then
  docker ps --format '{{.Names}}' | grep -q olcl-node1 || ./scripts/dev-up.sh > "$LOGS/dev-up.txt" 2>&1
  [[ -f .local/logs/ansible-apply.txt ]] && cp .local/logs/ansible-apply.txt "$LOGS/ansible-apply.txt"
  run smoke ./scripts/smoke.sh "$LOGS"
  second_run() {
    ./scripts/ansible.sh ansible-playbook site.yml > "$LOGS/ansible-second-run.txt" 2>&1 || return 1
    grep -A6 'PLAY RECAP' "$LOGS/ansible-second-run.txt"
    ! grep -E '^node[0-9].*changed=[1-9]' "$LOGS/ansible-second-run.txt"
  }
  run ansible-idempotency second_run
  drill() { ./scripts/drill.sh | tee "$LOGS/drill.txt"; }
  run drill drill
fi

echo; fail=0
for k in "${!result[@]}"; do echo "${result[$k]}  $k"; [[ ${result[$k]} == PASS ]] || fail=1; done | sort -k2 | tee "$OUT/summary.txt"
if grep -q FAIL "$OUT/summary.txt"; then exit 1; fi
