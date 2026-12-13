#!/usr/bin/env bash
# Phase 2: create the four EC2 machines with Terraform, then configure them
# with the same Ansible playbook over Session Manager (no SSH).
set -euo pipefail
cd "$(dirname "$0")/.." || exit 1
source scripts/lib.sh
source scripts/cloud.sh
OUT=proof/phase2-cloud/logs; mkdir -p "$OUT" .local

aws sts get-caller-identity --query Arn --output text | redact
./scripts/build-minio.sh
docker image inspect "${ANSIBLE_IMAGE}" >/dev/null 2>&1 || docker build -q --label "project=${SLUG}" -t "${ANSIBLE_IMAGE}" docker/ansible

log "terraform apply"
tf init -input=false >/dev/null
tf apply -input=false -auto-approve 2>&1 | tail -3
tf output -json nodes > "$NODES_JSON"
bucket=$(tf output -raw transfer_bucket)
vpc_cidr=$(tf output -raw vpc_cidr)

log "upload the MinIO binaries to the transfer bucket"
for f in minio mc; do aws s3 cp --only-show-errors ".local/bin/$f" "s3://$bucket/bin/$f"; done
url_minio=$(aws s3 presign "s3://$bucket/bin/minio" --expires-in 7200 --region "$AWS_REGION")
url_mc=$(aws s3 presign "s3://$bucket/bin/mc" --expires-in 7200 --region "$AWS_REGION")

log "wait for the SSM agent on all four machines"
for n in node1 node2 node3 node4; do
  id=$(node_id "$n")
  for _ in $(seq 1 60); do
    [[ "$(aws ssm describe-instance-information --region "$AWS_REGION" --filters "Key=InstanceIds,Values=$id" \
          --query 'InstanceInformationList[0].PingStatus' --output text)" == Online ]] && break
    sleep 5
  done
  log "  $n ($id) online in SSM"
done

log "write the cloud inventory (gitignored)"
mkdir -p ansible/inventories/aws
python - "$NODES_JSON" "$bucket" "$vpc_cidr" "$AWS_REGION" "$url_minio" "$url_mc" > ansible/inventories/aws/hosts.yml <<'PY'
import json, sys
nodes, bucket, cidr, region, url_minio, url_mc = json.load(open(sys.argv[1])), *sys.argv[2:]
inv = {"all": {
  "vars": {
    "ansible_connection": "community.aws.aws_ssm",
    "ansible_aws_ssm_bucket_name": bucket,
    "ansible_aws_ssm_region": region,
    "ansible_aws_ssm_s3_addressing_style": "virtual",
    "olcl_env": "aws",
    "cluster_cidr": cidr,
    "chrony_servers": ["169.254.169.123"],
    "minio_binary_urls": {"minio": url_minio, "mc": url_mc},
  },
  "hosts": {n: {"ansible_host": v["instance_id"], "ansible_aws_ssm_instance_id": v["instance_id"], "node_ip": v["private_ip"], "data_device": v["data_device"]}
            for n, v in nodes.items()},
  "children": {
    "controller": {"hosts": {"node1": {}}},
    "compute": {"hosts": {"node2": {}, "node3": {}}},
    "agents": {"hosts": {"node3": {}, "node4": {}}},
    "k3s_server": {"hosts": {"node2": {}}},
    "k3s_agents": {"hosts": {"node3": {}, "node4": {}}},
    "monitoring": {"hosts": {"node4": {}}},
    "storage": {"hosts": {n: {} for n in nodes}},
  }}}
print(json.dumps(inv, indent=2))
PY

log "ansible-playbook over SSM (log: $OUT/ansible-apply.txt)"
./scripts/ansible.sh ansible-playbook -i inventories/aws/hosts.yml site.yml 2>&1 | redact | tee "$OUT/ansible-apply.txt" | grep -E '^(PLAY|TASK|fatal)|changed=' || true
grep -qE 'failed=[1-9]|unreachable=[1-9]' "$OUT/ansible-apply.txt" && die "ansible failed in the cloud"
log "deploy done"
