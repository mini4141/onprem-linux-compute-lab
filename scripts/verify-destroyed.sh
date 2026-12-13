#!/usr/bin/env bash
# Phase 3 check: nothing billable left. Tagging API first (it can lag), then a
# direct describe for every resource type the project creates. Exit 1 if
# anything remains.
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
source scripts/lib.sh
R="--region ${AWS_REGION}"
left=0
check() {  # check <what> <command...>  (command prints ids of live resources)
  local what=$1; shift
  local found; found=$("$@" 2>&1 | tr -s '[:space:]' ' ' | sed 's/^ //; s/ $//; s/^None$//')
  if [[ -n "$found" ]]; then echo "LEFT  $what: $found"; left=1; else echo "OK    $what: none"; fi
}

echo "# verify-destroyed ${SLUG} $(date -u +%FT%TZ) region ${AWS_REGION}"
echo "## tagging API (Project=${SLUG})"
tagged=$(aws resourcegroupstaggingapi get-resources $R --tag-filters "Key=Project,Values=${SLUG}" \
          --query 'ResourceTagMappingList[].ResourceARN' --output text | tr '\t' '\n' | sed -E 's/[0-9]{12}/<account-id>/')
echo "${tagged:-none}"
echo "## direct describe calls"
check "EC2 instances (not terminated)" aws ec2 describe-instances $R --filters "Name=tag:Project,Values=${SLUG}" \
  "Name=instance-state-name,Values=pending,running,stopping,stopped,shutting-down" --query 'Reservations[].Instances[].InstanceId' --output text
check "EBS volumes" aws ec2 describe-volumes $R --filters "Name=tag:Project,Values=${SLUG}" --query 'Volumes[].VolumeId' --output text
check "EBS snapshots" aws ec2 describe-snapshots $R --owner-ids self --filters "Name=tag:Project,Values=${SLUG}" --query 'Snapshots[].SnapshotId' --output text
check "Elastic IPs" aws ec2 describe-addresses $R --filters "Name=tag:Project,Values=${SLUG}" --query 'Addresses[].AllocationId' --output text
check "Security groups" aws ec2 describe-security-groups $R --filters "Name=tag:Project,Values=${SLUG}" --query 'SecurityGroups[].GroupId' --output text
check "VPCs" aws ec2 describe-vpcs $R --filters "Name=tag:Project,Values=${SLUG}" --query 'Vpcs[].VpcId' --output text
check "NAT gateways" aws ec2 describe-nat-gateways $R --filter "Name=tag:Project,Values=${SLUG}" "Name=state,Values=pending,available" --query 'NatGateways[].NatGatewayId' --output text
check "S3 buckets" bash -c "aws s3api list-buckets --query 'Buckets[].Name' --output text | tr '\t' '\n' | grep '^${SLUG}-' || true"
check "IAM role" bash -c "aws iam get-role --role-name ${SLUG}-node --query Role.RoleName --output text 2>/dev/null || true"
check "IAM instance profile" bash -c "aws iam get-instance-profile --instance-profile-name ${SLUG}-node --query InstanceProfile.InstanceProfileName --output text 2>/dev/null || true"

if [[ -n "$tagged" && $left == 0 ]]; then
  echo "note: the tagging API still lists ARNs, but every direct describe call is empty (index lag)."
fi
echo "## result: $([[ $left == 0 ]] && echo 'nothing billable left' || echo 'RESOURCES REMAIN')"
exit $left
