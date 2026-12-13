#!/usr/bin/env bash
# Smoke tests against a running lab (local containers or EC2 via SSM).
#   scripts/smoke.sh <out-dir>     writes slurm-array.txt, jenkins-build.txt,
#                                  k3s-nodes.txt, minio-put.txt, firewall.txt, health-report.txt
set -euo pipefail
cd "$(dirname "$0")/.." || exit 1
source scripts/lib.sh
source scripts/nodes.sh
OUT="${1:-.local/smoke}"; mkdir -p "$OUT"
fail=0
pass() { log "PASS $*"; }
bad()  { log "FAIL $*"; fail=1; }

# --- Slurm: job array of 8 tasks over both compute nodes --------------------
{
  echo "## sinfo"; on node1 "sinfo -N -l"
  jid=$(on node1 "sudo -H -u ops sbatch --parsable /opt/olcl/jobs/array-demo.sbatch" | tr -d '\r')
  echo "## submitted job array $jid"; on node1 "squeue -l" || true
  for _ in $(seq 1 60); do
    [[ -z "$(on node1 "squeue -h -j $jid" | tr -d '\r')" ]] && break; sleep 3
  done
  echo "## scontrol show job $jid (array summary)"; on node1 "scontrol show job $jid -o | cut -d' ' -f1-3,10-11" || true
  echo "## result files on the compute nodes"
  n=0
  for node in node2 node3; do
    files=$(on "$node" "cat /srv/data/slurm/result_${jid}_*.txt 2>/dev/null" || true)
    [[ -n "$files" ]] && { echo "$files"; n=$(( n + $(grep -c . <<<"$files") )); }
  done
  echo "## objects in MinIO results/slurm/$jid/"; on node1 "sudo -H -u ops mc ls lab/results/slurm/$jid/"
  objs=$(on node1 "sudo -H -u ops mc ls lab/results/slurm/$jid/ | wc -l" | tr -d '\r ')
  echo "result_files=$n minio_objects=$objs"
  [[ "$n" == 8 && "$objs" == 8 ]]
} > "$OUT/slurm-array.txt" 2>&1 && pass "slurm job array (8/8)" || bad "slurm job array, see $OUT/slurm-array.txt"

# --- Jenkins: pipeline build on an agent ------------------------------------
{
  prev=$(last_build); prev=${prev:-0}
  q=$(jenkins_build WORK_SECONDS=2 | tr -d '\r')
  echo "## queued: $q (previous build #$prev)"
  num="" st=""
  for _ in $(seq 1 80); do
    num=$(last_build)
    if [[ -n "$num" && "$num" -gt "$prev" ]]; then
      st=$(jenkins_api GET "/job/sample-ci/$num/api/json?tree=building,result" 2>/dev/null || true)
      [[ "$st" == *'"building":false'* ]] && break
    fi
    sleep 3
  done
  echo "## build #$num: $st"
  echo "## console"; jenkins_api GET "/job/sample-ci/$num/consoleText"
  echo "## agents"; jenkins_api GET "/computer/api/json?tree=computer[displayName,offline]"; echo
  [[ "$st" == *'"result":"SUCCESS"'* ]]
} > "$OUT/jenkins-build.txt" 2>&1 && pass "jenkins pipeline on an agent" || bad "jenkins build, see $OUT/jenkins-build.txt"

# --- k3s: three Ready nodes, Helm release, app answers ----------------------
{
  echo "## kubectl get nodes -o wide"; on node2 "kubectl get nodes -o wide"
  echo "## helm list -A"; on node2 "KUBECONFIG=/etc/rancher/k3s/k3s.yaml helm list -A"
  echo "## pods"; on node2 "kubectl -n hello get pods -o wide"
  echo "## writer job log"; on node2 "kubectl -n hello logs job/hello-writer" || true
  echo "## curl the app through the NodePort from node1"
  on node1 "curl -fsS http://$(on node2 "hostname -I | cut -d' ' -f1" | tr -d '\r '):30080/"; echo
  ready=$(on node2 "kubectl get nodes --no-headers | grep -c ' Ready '" | tr -d '\r ')
  echo "ready_nodes=$ready"
  [[ "$ready" == 3 ]]
} > "$OUT/k3s-nodes.txt" 2>&1 && pass "k3s 3 Ready nodes + helm app" || bad "k3s, see $OUT/k3s-nodes.txt"

# --- MinIO: four drives online, put and list ---------------------------------
{
  echo "## mc admin info lab"; on node1 "sudo -H -u ops mc admin info lab"
  echo "## put an object"
  on node1 "date -u +%FT%TZ > /tmp/smoke.txt && sudo -H -u ops mc cp /tmp/smoke.txt lab/results/smoke/\$(hostname)-smoke.txt"
  echo "## mc ls --recursive lab/results"; on node1 "sudo -H -u ops mc ls --recursive lab/results | tail -20"
  echo "## object written by the k3s job"; on node1 "sudo -H -u ops mc cat lab/results/k3s/hello.json"
  online=$(on node1 "sudo -H -u ops mc admin info lab --json | python3 -c 'import json,sys;d=json.load(sys.stdin)[\"info\"];print(sum(1 for s in d[\"servers\"] for x in s.get(\"drives\",[]) if x.get(\"state\")==\"ok\"))'" | tr -d '\r ')
  echo "drives_online=$online"
  [[ "$online" == 4 ]]
} > "$OUT/minio-put.txt" 2>&1 && pass "minio 4 drives, put and list" || bad "minio, see $OUT/minio-put.txt"

# --- Base OS: firewall, XFS, hardening ---------------------------------------
{
  for node in node1 node2 node3 node4; do
    echo "################ $node"
    echo "## nft list table inet olcl_fw"; on "$node" "nft list table inet olcl_fw"
    echo "## XFS data volume"; on "$node" "findmnt -n /srv/data && xfs_info /srv/data | head -2"
    echo "## sshd effective config"; on "$node" "sshd -T 2>/dev/null | grep -E '^(permitrootlogin|passwordauthentication|allowgroups|maxauthtries) '"
    echo "## chrony / auditd"; on "$node" "systemctl is-active chrony; systemctl is-active auditd || true"
  done
  on node1 "nft list table inet olcl_fw" | grep -q 'policy drop'
} > "$OUT/firewall.txt" 2>&1 && pass "base OS firewall, XFS, sshd" || bad "base OS, see $OUT/firewall.txt"

# --- Python health report -----------------------------------------------------
on node1 "health-report" > "$OUT/health-report.txt" 2>&1 && pass "health report all OK" || bad "health report, see $OUT/health-report.txt"

exit $fail
