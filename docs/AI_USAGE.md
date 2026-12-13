# AI usage

Claude Code wrote most of this repository from `CLAUDE.md` and `SPECS.md`: the Ansible roles, Terraform, scripts, the Helm chart, the Python tooling and the docs.

How the output was checked:

- Every role ran against four fresh machines (systemd containers locally, EC2 in the cloud) and a second run had to report zero changes.
- `ansible-lint` (production profile), Molecule for the `base` and `slurm` roles, `terraform validate`, `helm lint` and Python unit tests run in `scripts/test-all.sh` and in GitHub Actions.
- The behaviour claims are backed by captured output in `proof/`: the Slurm array results, the Jenkins console, `kubectl get nodes`, the MinIO listing and the drill timeline.
- Fixes found along the way are listed in `docs/DECISIONS.md` and the project write-up.
