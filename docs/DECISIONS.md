# Decisions

One line each: date, decision, reason.

- 2026-12-13: AWS profile `deployer` (the shared profile) instead of `onprem-linux-compute-lab-deployer`. The operations guide now uses one shared profile for all AWS projects.
- 2026-12-13: MinIO server and `mc` built from source (tags RELEASE.2025-10-15T17-29-55Z and RELEASE.2025-08-13T08-35-41Z) in a `golang:1.25` container. Upstream no longer serves binaries (dl.min.io returns 410) or images. Cloud nodes fetch the binaries from the deploy bucket with presigned URLs and a sha256 check.
- 2026-12-13: MinIO runs distributed across all four nodes, one XFS drive each (erasure coded), so losing one node in the drill keeps the bucket readable and writable.
- 2026-12-13: Grafana Alloy ships the journal to Loki. Promtail is end of life and no longer in the Loki 3.7 release assets.
- 2026-12-13: Role layout: node1 controller (slurmctld, Jenkins controller, alert webhook), node2 compute (slurmd, k3s server), node3 compute (slurmd, Jenkins agent, k3s agent), node4 agent (Jenkins agent, k3s agent, Prometheus, Alertmanager, Loki, Grafana). MinIO on all four. node3 is both a Slurm node and a Jenkins agent, so the drill hits both.
- 2026-12-13: Slurm uses `proctrack/linuxproc` and `task/none` so the same config runs in systemd containers and on EC2 (no cgroup delegation needed).
- 2026-12-13: The NodeDown alert drives the response: Alertmanager calls a small Python webhook on the controller that drains the node in Slurm, and resumes it when the alert resolves.
- 2026-12-13: Jenkins agents are inbound WebSocket agents (no extra port). An init.groovy.d script cuts the wait for a lost agent from 5 min to 20 s (the plugin field has no system property). The pipeline wraps the node block in `retry(conditions: [agent(), nonresumable()])`, so a build that loses its agent re-queues on the other one.
- 2026-12-13: auditd is installed with rules everywhere but only started on real machines; the kernel audit subsystem is host-wide and is not namespaced for containers. chrony runs with `-x` in containers so it never steps the shared clock.
- 2026-12-13: Firewall is a dedicated nftables table (`inet olcl_fw`) loaded by its own unit, not `nftables.service`, whose stop action flushes the whole ruleset including k3s rules.
- 2026-12-13: The local data disk is a loop-mounted 3 GB XFS image; in the cloud it is a 4 GB gp3 EBS volume found by its volume id under /dev/disk/by-id.
- 2026-12-13: Ansible, ansible-lint and Molecule run in a container (`docker/ansible`), Python 3.13 because ansible-core 2.22 needs it on the control node. Nodes run Python 3.12 (Ubuntu 24.04). The container also holds the Session Manager plugin and AWS CLI v2 for the SSM connection and port forwarding, so nothing was installed on the host.
- 2026-12-13: Helm lint runs in the `alpine/helm` container; k3s nodes use Helm v4.3.3.
- 2026-12-13: Jenkins apt repo signed with the jenkins.io-2026 key (the 2023 key no longer verifies the Release file).
- 2026-12-13: /etc/hosts entries are managed on EC2 only. In containers Docker's embedded DNS resolves node1..node4 and Docker rewrites /etc/hosts on every restart.
- 2026-12-13: Alloy gets 256 MB and replays 1 h of journal on start; with 160 MB and 12 h it swapped at its cap and never opened its port. The playbook now checks readiness of Alloy, Loki, Prometheus, Alertmanager and Grafana, because systemd reports a unit started before a bad binary exits.
