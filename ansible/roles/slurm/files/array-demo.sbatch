#!/bin/bash
# Job array demo: 8 small tasks. Each counts primes in its own range, writes
# the result to the node's XFS data disk and uploads it to the MinIO bucket.
#SBATCH --job-name=primes
#SBATCH --array=0-7
#SBATCH --ntasks=1
#SBATCH --cpus-per-task=1
#SBATCH --output=/srv/data/slurm/primes_%A_%a.out
set -euo pipefail
lo=$(( SLURM_ARRAY_TASK_ID * 20000 ))
hi=$(( lo + 20000 ))
count=$(python3 - "$lo" "$hi" <<'PY'
import sys
lo, hi = int(sys.argv[1]), int(sys.argv[2])
print(sum(1 for n in range(max(lo, 2), hi) if all(n % d for d in range(2, int(n ** 0.5) + 1))))
PY
)
result="/srv/data/slurm/result_${SLURM_ARRAY_JOB_ID}_${SLURM_ARRAY_TASK_ID}.txt"
echo "task=${SLURM_ARRAY_TASK_ID} node=$(hostname) range=${lo}-${hi} primes=${count}" | tee "$result"
mc cp --quiet "$result" "lab/results/slurm/${SLURM_ARRAY_JOB_ID}/" >/dev/null
