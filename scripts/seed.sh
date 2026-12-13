#!/usr/bin/env bash
# Demo data: one Slurm job array and one Jenkins build, so dashboards never start empty.
set -euo pipefail
cd "$(dirname "$0")/.." || exit 1
source scripts/lib.sh
source scripts/nodes.sh
on node1 "sudo -H -u ops sbatch --parsable /opt/olcl/jobs/array-demo.sbatch" >/dev/null
jenkins_build WORK_SECONDS=1 >/dev/null
log "seeded: job array submitted, Jenkins build queued"
