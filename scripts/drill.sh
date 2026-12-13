#!/usr/bin/env bash
# Node failure drill (the headline behaviour).
#  1. Start a Jenkins build on agent-node3 (node3 is also a Slurm compute node).
#  2. Stop node3 (docker stop locally, ec2 stop-instances in the cloud).
#  3. Expect: Alertmanager fires NodeDown, the alert webhook drains node3 in
#     Slurm, the Jenkins build re-queues and passes on agent-node4.
#  4. Start node3 again: alert resolves, Slurm resumes the node, the Jenkins
#     agent, k3s node and MinIO drive come back.
# Prints a timeline; exits non-zero if any step did not happen.
set -euo pipefail
cd "$(dirname "$0")/.." || exit 1
source scripts/lib.sh
source scripts/nodes.sh
VICTIM=node3
T0=$(date +%s)
step() { printf '[t+%3ss] %s\n' "$(( $(date +%s) - T0 ))" "$*"; }
wait_for() {  # wait_for <timeout-s> <description> <command...>
  local timeout=$1 what=$2; shift 2
  local end=$(( $(date +%s) + timeout ))
  until "$@" >/dev/null 2>&1; do
    (( $(date +%s) > end )) && { step "TIMEOUT waiting for: $what"; return 1; }
    sleep 2
  done
  step "OK  $what"
}

am_alert() {  # firing NodeDown for the victim?
  on node4 "curl -fsS 'http://127.0.0.1:9093/api/v2/alerts?active=true&filter=alertname=\"NodeDown\"&filter=node=\"$VICTIM\"'" | grep -q '"state":"active"'
}
am_clear() { ! am_alert; }
slurm_state() { on node1 "sinfo -h -n $VICTIM -o %T" | tr -d '\r'; }
slurm_drained() { [[ "$(slurm_state)" == *drain* ]]; }
slurm_idle() { [[ "$(slurm_state)" == idle ]]; }
agent_online() { jenkins_api GET "/computer/agent-$1/api/json?tree=offline" | grep -q '"offline":false'; }
agent_busy() { jenkins_api GET "/computer/agent-$1/api/json?tree=idle" | grep -q '"idle":false'; }
ensure_agent_online() {  # undo a manual "mark offline" left by an earlier run
  jenkins_api GET "/computer/agent-$1/api/json?tree=temporarilyOffline" | grep -q '"temporarilyOffline":true' \
    && jenkins_api POST "/computer/agent-$1/toggleOffline" >/dev/null || true
}
agents_both_online() { agent_online node3 && agent_online node4; }
build_json() { jenkins_api GET "/job/sample-ci/$BUILD/api/json?tree=building,result"; }
build_done_ok() { build_json | grep -q '"result":"SUCCESS"'; }
node_exporter_up() {
  on node4 "curl -fsS 'http://127.0.0.1:9090/api/v1/query?query=up%7Bjob%3D%22node%22%2Cnode%3D%22$VICTIM%22%7D'" | grep -q '"1"\]'
}
k3s_ready() { on node2 "kubectl get node $VICTIM --no-headers" | grep -q ' Ready '; }
minio_4() {
  [[ "$(on node1 "sudo -H -u ops mc admin info lab --json | python3 -c 'import json,sys;d=json.load(sys.stdin)[\"info\"];print(sum(1 for s in d[\"servers\"] for x in s.get(\"drives\",[]) if x.get(\"state\")==\"ok\"))'" | tr -d '\r ')" == 4 ]]
}

stop_victim() {
  if [[ "$OLCL_TARGET" == local ]]; then docker stop -t 2 "olcl-$VICTIM" >/dev/null
  else aws ec2 stop-instances --force --region "$AWS_REGION" --instance-ids "$(node_id "$VICTIM")" >/dev/null; fi
}
start_victim() {
  if [[ "$OLCL_TARGET" == local ]]; then docker start "olcl-$VICTIM" >/dev/null
  else
    aws ec2 wait instance-stopped --region "$AWS_REGION" --instance-ids "$(node_id "$VICTIM")"
    aws ec2 start-instances --region "$AWS_REGION" --instance-ids "$(node_id "$VICTIM")" >/dev/null
  fi
}

echo "# Node failure drill ($OLCL_TARGET), victim: $VICTIM, $(date -u +%FT%TZ)"
step "pre-check"
ensure_agent_online node3; ensure_agent_online node4
trap 'ensure_agent_online node4' EXIT
wait_for 60 "Slurm $VICTIM idle" slurm_idle
wait_for 60 "agent-node3 and agent-node4 online" agents_both_online
on node1 "sinfo -N" | sed 's/^/    /'

step "start a long Jenkins build pinned to agent-$VICTIM for its first attempt"
jenkins_api POST "/computer/agent-node4/toggleOffline" --data-urlencode "offlineMessage=drill-first-attempt-on-$VICTIM" >/dev/null
jenkins_build WORK_SECONDS=60 >/dev/null
wait_for 90 "build running on agent-$VICTIM" agent_busy "$VICTIM"
BUILD=$(last_build)
jenkins_api POST "/computer/agent-node4/toggleOffline" >/dev/null
step "build #$BUILD is running on agent-$VICTIM; agent-node4 back online"
sleep 8

step ">>> stopping $VICTIM"
stop_victim
T_STOP=$(date +%s)
wait_for 120 "Alertmanager: NodeDown firing for $VICTIM" am_alert
wait_for 120 "Slurm: $VICTIM drained ($(slurm_state 2>/dev/null || true))" slurm_drained
step "Slurm state now: $(slurm_state)"
wait_for 300 "Jenkins build #$BUILD re-queued and passed" build_done_ok
built_on=$(jenkins_api GET "/job/sample-ci/$BUILD/consoleText" | grep -E 'build host:|Built on|Retrying|agent' | tr -d '\r' | sed 's/^/    /')
echo "$built_on"
grep -q 'Built on agent-node4' <<<"$built_on" || { step "FAIL: build did not finish on agent-node4"; exit 1; }
step "outage handled in $(( $(date +%s) - T_STOP ))s"

step ">>> starting $VICTIM again"
start_victim
wait_for 300 "node exporter on $VICTIM scraped again" node_exporter_up
wait_for 120 "Alertmanager: NodeDown resolved" am_clear
wait_for 120 "Slurm: $VICTIM resumed (idle)" slurm_idle
wait_for 180 "Jenkins agent-$VICTIM back online" agent_online "$VICTIM"
wait_for 180 "k3s node $VICTIM Ready" k3s_ready
wait_for 180 "MinIO 4/4 drives online" minio_4
on node1 "sinfo -N" | sed 's/^/    /'
step "drill complete: recovered $(( $(date +%s) - T_STOP ))s after the stop"
