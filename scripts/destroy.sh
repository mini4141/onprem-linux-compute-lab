#!/usr/bin/env bash
# Phase 3: remove everything. Idempotent and safe to re-run.
#  1. Drain Slurm and stop the services that hold data (best effort).
#  2. Delete EBS snapshots tagged for the project (none are made today, checked anyway).
#  3. terraform destroy (the transfer bucket is force-destroyable).
set -uo pipefail
cd "$(dirname "$0")/.."
source scripts/lib.sh
source scripts/cloud.sh
P="Project=${SLUG}"

if [[ -s "$NODES_JSON" ]] && aws ec2 describe-instances --region "$AWS_REGION" --instance-ids "$(node_id node1)" \
     --query 'Reservations[0].Instances[0].State.Name' --output text 2>/dev/null | grep -q running; then
  log "drain Slurm and stop services"
  ssm_run node1 "scontrol update nodename=node2,node3 state=drain reason=destroy; systemctl stop jenkins slurmctld" || true
  for n in node2 node3 node4; do ssm_run "$n" "systemctl stop k3s k3s-agent minio 2>/dev/null; true" >/dev/null 2>&1 || true; done
fi

log "delete project snapshots"
for s in $(aws ec2 describe-snapshots --region "$AWS_REGION" --owner-ids self --filters "Name=tag:Project,Values=${SLUG}" \
             --query 'Snapshots[].SnapshotId' --output text); do
  aws ec2 delete-snapshot --region "$AWS_REGION" --snapshot-id "$s" && log "  deleted $s"
done

log "terraform destroy"
tf init -input=false >/dev/null 2>&1
tf destroy -input=false -auto-approve 2>&1 | tail -3
rm -f "$NODES_JSON" ansible/inventories/aws/hosts.yml
log "destroy done; run scripts/verify-destroyed.sh"
