# shellcheck shell=bash
# AWS helpers for the cloud phase. Source it after lib.sh.
export OLCL_TARGET=aws
NODES_JSON=.local/tf-nodes.json

tf() { (cd infra && terraform "$@"); }

node_id() { python -c 'import json,sys;print(json.load(open(sys.argv[1]))[sys.argv[2]]["instance_id"])' "$NODES_JSON" "$1"; }

# Run a shell command on a node through SSM Run Command (no SSH). Prints stdout,
# returns the command's exit code.
ssm_run() {
  local node=$1 cmd=$2 id cid status
  id=$(node_id "$node")
  local b64; b64=$(printf '%s' "$cmd" | base64 -w0)
  cid=$(aws ssm send-command --region "$AWS_REGION" --instance-ids "$id" --document-name AWS-RunShellScript \
        --parameters "{\"commands\":[\"echo $b64 | base64 -d > /tmp/olcl-cmd.sh && bash -l /tmp/olcl-cmd.sh\"],\"executionTimeout\":[\"600\"]}" \
        --query Command.CommandId --output text)
  while :; do
    sleep 1
    status=$(aws ssm get-command-invocation --region "$AWS_REGION" --command-id "$cid" --instance-id "$id" \
             --query Status --output text 2>/dev/null || echo Pending)
    [[ $status == Pending || $status == InProgress || $status == Delayed ]] || break
  done
  aws ssm get-command-invocation --region "$AWS_REGION" --command-id "$cid" --instance-id "$id" \
    --query StandardOutputContent --output text
  [[ $status == Success ]]
}

# Port forwarding through Session Manager for the screenshots:
# node1:8080 -> 18080 (Jenkins), node4:3000 -> 13000 (Grafana), node4:9090 -> 19090 (Prometheus)
tunnel_up() {
  docker rm -f olcl-tunnel >/dev/null 2>&1 || true
  local n1 n4; n1=$(node_id node1); n4=$(node_id node4)
  docker run -d --name olcl-tunnel --label "project=${SLUG}" \
    -v "$(cygpath -m "$HOME/.aws"):/root/.aws:ro" -e AWS_PROFILE -e AWS_REGION="$AWS_REGION" \
    --entrypoint bash "${ANSIBLE_IMAGE}" -c "
      fwd() { aws ssm start-session --target \$1 --document-name AWS-StartPortForwardingSession \
              --parameters portNumber=\$2,localPortNumber=\$3 > /tmp/fwd-\$3.log 2>&1 & }
      fwd $n1 8080 18080; fwd $n4 3000 13000; fwd $n4 9090 19090; wait" >/dev/null
  for port in 18080 13000 19090; do
    for _ in $(seq 1 30); do
      docker exec olcl-tunnel bash -c "curl -s -o /dev/null http://127.0.0.1:$port/" && break; sleep 2
    done
  done
  log "SSM port forwarding up (inside container olcl-tunnel)"
}
tunnel_down() { docker rm -f olcl-tunnel >/dev/null 2>&1 || true; }

# Mask account ids, instance ids stay (they are destroyed anyway), public IPs go.
redact() {
  sed -u -E 's/[0-9]{12}/<account-id>/g; s/AKIA[0-9A-Z]{16}/<access-key>/g;
          s/(PublicIp(Address)?"?[:=] *"?)[0-9.]+/\1<public-ip>/g;
          s/ec2-[0-9-]+\.ap-southeast-2\.compute\.amazonaws\.com/<public-dns>/g'
}
