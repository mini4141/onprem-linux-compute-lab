# On-Prem Style Linux Compute Lab

Four Linux machines, turned by Ansible into a small compute site: a Slurm batch cluster, a Jenkins CI farm, a three-node k3s cluster and a distributed MinIO object store, watched by Prometheus, Alertmanager, Loki and Grafana. The same roles run on four systemd containers on a laptop and on four EC2 instances reached only through Session Manager. A node failure drill proves the site recovers on its own.

## The problem

Plenty of teams run their own machines rather than a managed cloud: research groups with batch clusters, companies with their own CI farms and storage. The work there is Linux administration, configuration management that can be re-run safely, schedulers, CI agents, storage, monitoring, and knowing what happens when a machine dies. This lab builds that site from four blank Ubuntu 24.04 machines and then breaks one on purpose.

## Architecture

```mermaid
flowchart LR
  TF[Terraform<br/>VPC, security group, EC2, EBS, SSM role] --> N1 & N2 & N3 & N4
  AN[Ansible site.yml<br/>8 roles] -->|docker exec locally<br/>Session Manager in AWS| N1 & N2 & N3 & N4
  subgraph N1[node1 controller]
    SC[slurmctld] --- JK[Jenkins controller] --- WH[alert webhook<br/>Python]
  end
  subgraph N2[node2 compute]
    SD2[slurmd] --- K3S[k3s server + Helm]
  end
  subgraph N3[node3 compute]
    SD3[slurmd] --- JA3[Jenkins agent] --- KA3[k3s agent]
  end
  subgraph N4[node4 agent and monitoring]
    JA4[Jenkins agent] --- KA4[k3s agent] --- MON[Prometheus, Alertmanager,<br/>Loki, Grafana]
  end
  MI[(MinIO, erasure coded:<br/>one XFS drive per node)]
  N1 & N2 & N3 & N4 --- MI
  MON -->|NodeDown webhook| WH -->|scontrol drain / resume| SC
```

Every node also runs the base hardening (users, sudo, SSH config, auditd, chrony, an nftables input policy of drop), a Prometheus node exporter and Grafana Alloy shipping the journal to Loki.

## The headline: node failure drill

`scripts/drill.sh` starts a Jenkins build on node3's agent, then stops node3 (a `docker stop` locally, `ec2 stop-instances` in AWS). On EC2:

| Time after the stop | What happened |
|---|---|
| 34 s | Prometheus sees the node exporter gone; Alertmanager fires **NodeDown** |
| 51 s | The alert webhook runs `scontrol update state=drain`: Slurm sends no new jobs to node3 |
| about 2 min | Jenkins gives up on agent-node3 after 20 s, `retry(conditions: [agent()])` re-queues the build, it passes on agent-node4 (including 60 s of simulated work) |
| node3 started again | alert resolves, the webhook resumes node3 in Slurm, the Jenkins agent reconnects, the k3s node is Ready, MinIO is back to 4/4 drives |
| 197 s | fully recovered |

Locally the same drill recovers in about 115 s. The timelines are in [`proof/phase1-local/logs/drill.txt`](../proof/phase1-local/logs/drill.txt) and [`proof/phase2-cloud/logs/cloud-drill.txt`](../proof/phase2-cloud/logs/cloud-drill.txt).

![Grafana during the AWS drill: node3 down then up, the cluster logs](../proof/phase2-cloud/screenshots/02-cloud-grafana.png)

![Jenkins: the first attempt aborted on node3, the retry passed on node4](../proof/phase1-local/screenshots/01-jenkins.png)

## Stack and the requirement each part covers

| Requirement | How it is shown | Proof |
|---|---|---|
| Linux administration and hardening | `base` role: ops user with fixed uid, sudoers validated with visudo, sshd drop-in validated with `sshd -t` (no root, no passwords), auditd rules, chrony (Amazon Time Sync in AWS), nftables input policy drop | `logs/firewall.txt` |
| Ansible, idempotency | 8 roles, one `site.yml` for both environments; the second run reports `changed=0` on every node, locally and over SSM | `logs/ansible-second-run.txt` |
| Terraform | VPC, public subnet without NAT, security group with intra-cluster rules only, 4 × t3.small, 4 encrypted gp3 data volumes, SSM instance profile, transfer bucket | `phase2-cloud/resources.txt` |
| cloud-init | names each machine at first boot; Ansible does the rest | `infra/cloud-init.yaml.tftpl` |
| Jenkins CI with agents | Jenkins configured as code (JCasC), two inbound WebSocket agents as systemd services, pipeline from `ci/Jenkinsfile` | `logs/jenkins-build.txt`, `screenshots/01-jenkins.png` |
| Slurm | controller plus two compute nodes, munge key shared by Ansible, an 8-task job array over both nodes, each task uploads its result to MinIO | `logs/slurm-array.txt` |
| Kubernetes and Helm | k3s server and two agents (pinned binary, own systemd units), a Helm chart with an app and a Job that writes to MinIO | `logs/k3s-nodes.txt` |
| Object and block storage | MinIO distributed over four XFS drives (EBS gp3 in AWS, loop images locally), survives the loss of one node | `logs/minio-put.txt` |
| Prometheus, Grafana, Alertmanager, Loki | node exporters, MinIO metrics, NodeDown rule, Alertmanager webhook, Loki through Alloy, a provisioned "Cluster health" dashboard | `screenshots/02-grafana.png`, `04`, `05` |
| Incident response | alert-driven drain and resume of Slurm nodes, the drill script with a timeline | `logs/drill.txt` |
| Python and Bash | `tools/health_report.py` and `tools/alert_sink.py` (stdlib), POSIX bash scripts for every job | `logs/health-report.txt` |
| Access without SSH | Ansible's `aws_ssm` connection, SSM Run Command for tests, SSM port forwarding for screenshots; no inbound rule from the internet | `phase2-cloud/logs/ssm-session.txt` |
| Docker | four systemd containers stand in for the machines; Ansible, Molecule and Playwright run in containers | `compose.yaml`, `docker/` |
| CI for the repo | GitHub Actions: terraform validate, helm lint, Python tests, shellcheck, ansible-lint (production profile), Molecule for `base` and `slurm` | `.github/workflows/ci.yml` |

GPU nodes, InfiniBand, BGP and Oracle databases appear in the roles this targets. They are out of scope here: Slurm and MinIO stand in for the HPC and storage parts, and there is no real bare metal or multi-site network.

## What was hard

- **MinIO is no longer distributed as binaries or images.** dl.min.io returns 410 and the Docker images are gone, so `scripts/build-minio.sh` builds `minio` and `mc` from tagged source. Cloud nodes fetch them from the deploy bucket with presigned URLs and a sha256 check.
- **A lost Jenkins agent took 5 minutes to give up.** The pipeline's `retry(agent())` only re-queues once the shell step gives up, and the documented system property for that timeout is not read by the current plugin. The field is static, so an `init.groovy.d` script sets it to 20 s.
- **Idempotency is easy to lose.** Three tasks reported changes on every run: `mc mb --ignore-existing` always printed "created", the pipeline's `properties()` step rewrote the job config that Ansible manages, and Docker rewrites `/etc/hosts` on every container restart. All three are fixed, and the second run is `changed=0` locally and in AWS.
- **systemd says "started" before a broken binary dies.** Alloy and Loki came out of their zip files without the executable bit, and Alloy then swapped at its memory limit while replaying 12 hours of journal. The playbook passed anyway. Now it checks the readiness endpoint of every monitoring service.
- **The same roles on containers and EC2.** auditd cannot run inside a container (the kernel audit log is host-wide), chrony must not step a shared clock (`-x`), the firewall needs its own nftables table so it does not flush k3s rules, and the data disk is found by EBS volume id under `/dev/disk/by-id` in AWS and is a loop image locally.
- **Jenkins moved on.** The 2023 apt signing key no longer verifies the repository, and a JCasC option for the crumb issuer was removed; both broke a fresh install.

## Cloud cost

AWS ap-southeast-2, resources alive for 75 minutes (10:12 to 11:27 UTC): four t3.small instances, four 20 GB root and four 4 GB data gp3 volumes, four public IPv4 addresses, an S3 bucket and SSM. No NAT gateway, load balancer or managed database. Estimate: **about 0.20 USD**. `scripts/verify-destroyed.sh` confirmed nothing billable was left.

## Reproduce

```bash
# local (Docker Desktop, Git Bash)
scripts/dev-up.sh          # four machines, the playbook, demo data
scripts/test-all.sh        # every layer incl. the drill
scripts/capture-proof.sh phase1
scripts/dev-down.sh

# AWS (profile "deployer", ap-southeast-2)
scripts/deploy.sh
OLCL_TARGET=aws scripts/smoke.sh proof/phase2-cloud/logs
OLCL_TARGET=aws scripts/drill.sh
scripts/capture-proof.sh phase2
scripts/destroy.sh && scripts/verify-destroyed.sh
```

All proof is indexed in [`proof/README.md`](../proof/README.md).
