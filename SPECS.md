# SPECS.md: On-Prem Style Linux Compute Lab

## 1. Summary

A small on-premises style compute site. Terraform creates four Linux machines; Ansible configures them as a Slurm cluster for batch jobs, a Jenkins CI farm, a k3s Kubernetes cluster and an object store. Prometheus and Grafana show node health, and a drill proves the platform recovers from a node failure.

**Demo story:**
1. Run Terraform and Ansible against four fresh machines.
2. Submit a Slurm job array and show the results.
3. Run a Jenkins pipeline on both agents.
4. Deploy a sample app to k3s with Helm and write an object to MinIO.
5. Run the node failure drill and watch Grafana and Alertmanager.
6. Run Ansible again and show zero changes.

## 2. Requirement coverage matrix

Each row is a requirement found in the mapped jobs, in generic words (no company names). `Covered by` points to code or config. `Proof` points to a file in `proof/`.

| Requirement | Covered by | Proof |
|---|---|---|
| Linux administration and hardening | `ansible/roles/base` | `logs/ansible-apply.txt` |
| Ansible configuration management, idempotency | `ansible/` | `logs/ansible-second-run.txt` |
| Terraform provisioning | `infra/` | `phase2-cloud/resources.txt` |
| Jenkins CI with agents | `ansible/roles/jenkins`, `ci/Jenkinsfile` | `screenshots/01-jenkins.png` |
| Slurm batch scheduling | `ansible/roles/slurm` | `logs/slurm-array.txt` |
| Kubernetes (k3s) and Helm | `ansible/roles/k3s`, `charts/` | `logs/k3s-nodes.txt` |
| Object and block storage (MinIO, XFS volumes) | `ansible/roles/minio` | `logs/minio-put.txt` |
| Prometheus, Grafana, alerting | `observability/` | `screenshots/02-grafana.png` |
| Incident response, failure drill | `scripts/drill.sh` | `logs/drill.txt` |
| Python and Bash automation | `tools/` | `logs/health-report.txt` |
| Networking basics (security groups, firewall, DNS) | `infra/network.tf` | `logs/firewall.txt` |
| Secure access without SSH (Session Manager) | `infra/ssm.tf` | `logs/ssm-session.txt` |

Mapped jobs (internal, kept out of the repo): 44, 48, 55, 57. Headline items: Linux administration, Ansible, Terraform, Jenkins CI, Kubernetes, Slurm, storage, Prometheus/Grafana.

## 3. Architecture

```mermaid
flowchart LR
  TF[Terraform] --> N1[node1 controller]
  TF --> N2[node2 compute]
  TF --> N3[node3 compute]
  TF --> N4[node4 agent]
  AN[Ansible roles] --> N1
  AN --> N2
  AN --> N3
  AN --> N4
  N1 --> SL[Slurm ctld]
  N2 --> SD[slurmd]
  N3 --> SD
  N1 --> JK[Jenkins]
  N4 --> JA[agent]
  N1 --> K3[k3s server]
  N2 --> MI[MinIO]
  N1 --> PR[Prometheus Grafana]
```

## 4. Repository layout

```
infra/          Terraform
ansible/        inventory, roles, playbooks
ci/             Jenkinsfile
charts/         sample Helm chart
observability/  Prometheus rules, dashboards
tools/          health report
scripts/  docs/  tests/ (molecule)  proof/
```

## 5. Features (end-to-end)

### F1: Base platform
- Ansible `base` role: users, SSH config, auditd, chrony, firewall, XFS data volume.
- **Accept:** a second run reports zero changed tasks.

### F2: Slurm cluster
- Controller and two compute nodes; `sbatch` job array of 8 small jobs.
- **Accept:** all eight tasks finish and the output files exist.

### F3: CI farm
- Jenkins controller and two agents; a pipeline builds and tests a small sample.
- **Accept:** the build runs on an agent and passes.

### F4: Kubernetes and storage
- k3s with three nodes; Helm installs a sample app; MinIO stores an object written by a job.
- **Accept:** `kubectl get nodes` shows three Ready nodes and the object is listed.

### F5: Monitoring and drill
- Node exporters, Grafana dashboard, node-down alert; `drill.sh` stops one node and restores it.
- **Accept:** the alert fires, the build re-queues and the node returns.

## 6. Data model

- Ansible inventory groups: `controller`, `compute`, `agents`
- Slurm `slurm.conf` with two nodes
- MinIO bucket `results`

## 7. Interfaces

- **CLI:** `sbatch`, `squeue`, `kubectl`, `mc`
- **Jenkins:** pipeline `ci/Jenkinsfile`
- **Grafana:** dashboard `Cluster health`

## 8. Test plan

| Layer | Test |
|---|---|
| Static | `terraform validate`, `ansible-lint` |
| Role | Molecule for the `base` and `slurm` roles |
| Smoke | Slurm job array, Jenkins build, MinIO put |
| Drill | `drill.sh` end to end |
| Chart | `helm lint` |

## 9. Phase 1: Local

Docker Compose starts four systemd-enabled Ubuntu containers on one network as the stand-in machines; the same Ansible inventory targets them. Terraform is only validated locally.

- [ ] `tests/`: lint, molecule and smoke outputs
- [ ] `logs/`: Ansible runs, Slurm array, k3s nodes, MinIO put, drill
- [ ] `screenshots/01-jenkins.png`, `02-grafana.png`

## 10. Phase 2: Cloud (AWS)

| Local | AWS |
|---|---|
| systemd containers | four t3.small EC2 instances |
| Docker volumes | EBS gp3 volumes with XFS |
| exec into container | Session Manager (SSM) connection |
| Compose network | VPC and security groups |

`scripts/deploy.sh`:
1. `terraform apply` creates VPC, security groups, four EC2 instances, volumes and the SSM instance profile.
2. Run the Ansible playbook through the SSM plugin.
3. Run the Slurm, Jenkins, k3s and MinIO smoke tests.
4. Run `drill.sh` and capture Grafana and the logs.

- [ ] `screenshots/01-cloud-jenkins.png`, `02-cloud-grafana.png`
- [ ] `logs/cloud-drill.txt`, `resources.txt`

## 11. Phase 3: Destroy

`destroy.sh` stops services, deletes any snapshots, then runs `terraform destroy`. `verify-destroyed.sh` checks for no EC2 instances, EBS volumes, snapshots, elastic IPs or security groups tagged for the project.

## 12. Out of scope

No GPUs, no InfiniBand, no real bare metal, no Oracle databases, no multi-site networking.
