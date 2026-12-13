# On-Prem Style Linux Compute Lab

[![ci](https://github.com/mini4141/onprem-linux-compute-lab/actions/workflows/ci.yml/badge.svg)](https://github.com/mini4141/onprem-linux-compute-lab/actions/workflows/ci.yml)

A small on-premises style compute site built the way teams that run their own machines do it. Four Linux machines are turned by Ansible into:

- a **Slurm** batch cluster (controller and two compute nodes),
- a **Jenkins** CI farm (controller and two inbound agents),
- a three-node **k3s** Kubernetes cluster with a **Helm**-installed app,
- a distributed **MinIO** object store over four **XFS** drives,
- **Prometheus**, **Alertmanager**, **Loki** and **Grafana** watching all of it.

Locally the four machines are systemd containers in Docker. In the cloud they are four EC2 instances created by **Terraform** and reached only through **Session Manager** (no SSH, no inbound ports). The Ansible roles are the same.

The headline behaviour is a **node failure drill**: stop a node and watch Alertmanager fire, Slurm drain the node, the running Jenkins build re-queue and pass on the other agent, and everything return when the node comes back.

## Architecture

```mermaid
flowchart LR
  TF[Terraform<br/>VPC, SG, EC2, EBS, SSM role] --> N1 & N2 & N3 & N4
  AN[Ansible roles<br/>base, slurm, jenkins, k3s, minio, monitoring] -->|docker exec locally<br/>SSM in the cloud| N1 & N2 & N3 & N4
  subgraph N1[node1 controller]
    SC[slurmctld] --- JK[Jenkins controller] --- WH[alert webhook]
  end
  subgraph N2[node2 compute]
    SD2[slurmd] --- K3S[k3s server]
  end
  subgraph N3[node3 compute]
    SD3[slurmd] --- JA3[Jenkins agent] --- KA3[k3s agent]
  end
  subgraph N4[node4 agent and monitoring]
    JA4[Jenkins agent] --- KA4[k3s agent] --- MON[Prometheus, Alertmanager,<br/>Loki, Grafana]
  end
  MI[(MinIO: one XFS drive on each node)]
  N1 & N2 & N3 & N4 --- MI
  MON -->|NodeDown| WH -->|scontrol drain/resume| SC
```

## Quickstart (local)

Needs Docker Desktop and Git Bash. Everything else runs in containers.

```bash
scripts/dev-up.sh      # build images, start node1..node4, run the playbook, seed demo data
scripts/test-all.sh    # lint, Molecule, smoke tests, second run (0 changes), drill
scripts/drill.sh       # the node failure drill on its own
scripts/dev-down.sh    # remove the containers and volumes
```

Jenkins http://127.0.0.1:19080, Grafana http://127.0.0.1:19300 (dashboard "Cluster health"), Prometheus http://127.0.0.1:19090. Anonymous users have read access; the admin password is in the generated `.env`.

## Cloud (AWS, ap-southeast-2)

```bash
scripts/deploy.sh                 # terraform apply + ansible over SSM
OLCL_TARGET=aws scripts/smoke.sh proof/phase2-cloud/logs
scripts/capture-proof.sh phase2   # screenshots through SSM port forwarding
scripts/destroy.sh && scripts/verify-destroyed.sh
```

Four t3.small instances with a gp3 data volume each, one public subnet without NAT, a security group with intra-cluster rules only, and an instance role for Session Manager.

## Repository

| Path | What |
|---|---|
| `infra/` | Terraform: VPC, security group, EC2, EBS, SSM instance profile, transfer bucket |
| `ansible/` | Inventories, `site.yml`, roles `base`, `minio`, `slurm`, `jenkins`, `jenkins_agent`, `k3s`, `monitoring`, `ops_tools` (Molecule scenarios under `base` and `slurm`) |
| `ci/` | `Jenkinsfile` and the sample project the CI farm builds |
| `charts/hello` | Sample Helm chart: app plus a Job that writes to MinIO |
| `observability/` | Alert rules and the Grafana dashboard |
| `tools/` | Python health report and the Alertmanager webhook |
| `scripts/` | dev-up/down, test-all, smoke, drill, deploy, destroy, verify, capture-proof |
| `docker/` | The systemd node image and the Ansible runner image |

Proof: [`proof/README.md`](proof/README.md). Write-up: [`docs/PORTFOLIO.md`](docs/PORTFOLIO.md). Decisions: [`docs/DECISIONS.md`](docs/DECISIONS.md).
