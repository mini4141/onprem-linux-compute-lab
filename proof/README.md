# Proof index

Each line: artifact, then what it proves. Phase 1 runs on four systemd containers (the local stand-in for bare metal); Phase 2 on four EC2 t3.small instances reached through Session Manager.

## Phase 1: local

### Tests (`phase1-local/tests/`)

- `summary.txt`: every layer of `scripts/test-all.sh` and its result.
- `terraform-validate.log`: `terraform fmt -check` and `terraform validate` pass for `infra/`.
- `ansible-lint.log`: all roles and playbooks pass ansible-lint with the production profile.
- `helm-lint.log`: the sample chart lints clean.
- `python-unit.log`: unit tests for the alert webhook (drain on firing, resume on resolved) and the health report.
- `molecule-base.log`, `molecule-slurm.log`: the `base` and `slurm` roles converge on a fresh systemd container, pass the idempotence step (zero changes) and their verify checks (XFS mount, firewall, sshd effective config, uid; Slurm node idle and `srun` works).
- `smoke.log`, `ansible-idempotency.log`, `drill.log`: pass/fail of the lab layers; the evidence is in `logs/`.

### Logs (`phase1-local/logs/`)

- `ansible-apply.txt`: the first run of `site.yml` against four fresh machines, every role, zero failures.
- `ansible-second-run.txt`: the second run reports `changed=0` on all four nodes.
- `slurm-array.txt`: an 8-task job array spread over node2 and node3; all eight result files exist and all eight objects are in MinIO.
- `jenkins-build.txt`: the pipeline from `ci/Jenkinsfile` runs on an inbound agent and passes; both agents online.
- `k3s-nodes.txt`: three Ready k3s nodes, the Helm release, the app answering through its NodePort, and the Job that wrote to MinIO.
- `minio-put.txt`: MinIO with 4/4 drives online (one XFS drive per node), an object put and listed, and the object written by the k3s Job.
- `firewall.txt`: per node: the nftables table (input policy drop), the XFS data volume, the hardened sshd effective config, chrony.
- `health-report.txt`: the Python health report, every check OK.
- `drill.txt`: the node failure drill timeline: node3 stopped, NodeDown fires, the webhook drains node3 in Slurm, the running Jenkins build gives up on agent-node3 after 20 s, re-queues and passes on agent-node4; node3 restarted, the alert resolves, Slurm resumes the node, the agent, k3s node and MinIO drive come back.
- `dev-up.txt`: the full `scripts/dev-up.sh` output of the clean build.

### Screenshots (`phase1-local/screenshots/`)

- `01-jenkins.png`: the `sample-ci` job with the stage view; the drill build that re-queued is in the history.
- `02-grafana.png`: the "Cluster health" dashboard after the drill: node3 down then up in the state timeline, MinIO drives, CPU, memory, XFS usage and the Loki log panel.
- `03-jenkins-agents.png`: the controller and both agents.
- `04-prometheus-targets.png`: every scrape target up.
- `05-prometheus-alert-rules.png`: the NodeDown and DataDiskFilling rules.

## Phase 2: AWS (ap-southeast-2, four t3.small, Session Manager only)

- `phase2-cloud/resources.txt`: Terraform state list and describe output: four instances (IMDSv2 required, SSM instance profile), encrypted gp3 data volumes, the security group with intra-cluster ingress only, the VPC, no NAT gateway.
- `phase2-cloud/tests/summary.txt`: every cloud test and its result.
- `phase2-cloud/logs/ansible-apply.txt`: the playbook over the SSM connection plugin, zero failures on four fresh EC2 machines.
- `phase2-cloud/logs/ansible-second-run.txt`: second run over SSM, `changed=0` on all four nodes (after the drill rebooted node3).
- `phase2-cloud/logs/slurm-array.txt`, `jenkins-build.txt`, `k3s-nodes.txt`, `minio-put.txt`, `firewall.txt`, `health-report.txt`: the same smoke tests as Phase 1, run through SSM Run Command; auditd is active on EC2 and the data volume is the EBS disk.
- `phase2-cloud/logs/cloud-drill.txt`: the drill on EC2 (`ec2 stop-instances` / `start-instances`): NodeDown at 34 s, Slurm drained at 51 s, the Jenkins build re-queued and passed on agent-node4, full recovery 197 s after the stop.
- `phase2-cloud/logs/ssm-session.txt`: all four instances Online in SSM, the Ansible `aws_ssm` connection, Session Manager session history, the input firewall policy, the security group without internet ingress.
- `phase2-cloud/screenshots/01..05-cloud-*.png`: Jenkins, Grafana (node3 down then up, live cluster logs), agents, Prometheus targets and alert rules, taken through SSM port forwarding.

## Phase 3: destroy

- `phase3-destroy/destroy.txt`: `scripts/destroy.sh`: services stopped, no snapshots to delete, Terraform destroyed 28 resources.
- `phase3-destroy/verify-destroyed.txt`: every direct describe call empty (instances, volumes, snapshots, EIPs, security groups, VPCs, NAT gateways, S3, IAM), exit 0. The tagging API still listed ARNs of terminated resources (index lag), as noted in the file.
