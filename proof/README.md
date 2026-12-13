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
