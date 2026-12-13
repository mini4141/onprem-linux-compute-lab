# PROGRESS

Cloud window start: _not started_

## Baseline (operation 4, 2026-12-13 05:40Z)

- Free on C: 42 GB
- `docker system df`: 3 images 2.842 GB, 3 containers, 10 volumes (512.6 MB), build cache 0
- Containers: casebook-embeddings, casebook-vector-db, roblox-trend-analytics-postgres-1
- Networks: bridge, casebook_default, host, kind, none, roblox-trend-analytics_default
- Volumes: 10 (8 anonymous, casebook_novelty-models, casebook_novelty-postgres, roblox-trend-analytics_radar_postgres)
- kind clusters: none. `docker_data.vhdx` 8.02 GB (8021606400 bytes)
- Caches: Terraform plugin cache 1.8 GB (aws 6.74.0, random 3.9.1 already present), pip cache 147 MB, no ~/.ansible

## Phases

- [x] Phase 0: scaffold
- [ ] Phase 1: local build and proof
- [ ] Phase 2: cloud showcase
- [ ] Phase 3: destroy and verify
- [ ] Phase 4: write-up

## Stack coverage (CLAUDE.md §2 / SPECS.md §2)

- [ ] Linux administration and hardening (`ansible/roles/base`)
- [ ] Ansible configuration management, idempotency (`ansible/`)
- [ ] Terraform provisioning (`infra/`)
- [ ] Jenkins CI with agents (`ansible/roles/jenkins`, `ansible/roles/jenkins_agent`, `ci/Jenkinsfile`)
- [ ] Slurm batch scheduling (`ansible/roles/slurm`)
- [ ] Kubernetes (k3s) and Helm (`ansible/roles/k3s`, `charts/`)
- [ ] Object and block storage (MinIO, XFS volumes) (`ansible/roles/minio`, `ansible/roles/base`)
- [ ] Prometheus, Grafana, alerting, Loki (`ansible/roles/monitoring`, `observability/`)
- [ ] Incident response, failure drill (`scripts/drill.sh`, `tools/alert_sink.py`)
- [ ] Python and Bash automation (`tools/`, `scripts/`)
- [ ] Networking basics: security groups, firewall, DNS (`infra/network.tf`, base role nftables, /etc/hosts)
- [ ] Secure access without SSH: Session Manager (`infra/ssm.tf`, `scripts/cloud.sh`)
- [ ] Docker (local stand-in machines, tooling containers), cloud-init (`infra/cloud-init.yaml.tftpl`)
- [ ] GitHub Actions (`.github/workflows/ci.yml`), Markdown and Mermaid docs

## Phase 1: Local (SPECS §9)

- [ ] `tests/`: lint, molecule and smoke outputs
- [ ] `logs/`: Ansible runs, Slurm array, k3s nodes, MinIO put, drill
- [ ] `screenshots/01-jenkins.png`, `02-grafana.png`
- [ ] `scripts/test-all.sh` green, CI green on `main`

## Phase 2: Cloud (SPECS §10)

- [ ] `screenshots/01-cloud-jenkins.png`, `02-cloud-grafana.png`
- [ ] `logs/cloud-drill.txt`, `resources.txt`

## Phase 3: Destroy (SPECS §11)

- [ ] `destroy.sh` run, `verify-destroyed.sh` exit 0, `proof/phase3-destroy/verify-destroyed.txt`
