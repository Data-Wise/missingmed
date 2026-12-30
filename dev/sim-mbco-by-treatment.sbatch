#!/bin/bash
#SBATCH --job-name=mbco_by_trt
#SBATCH --output=logs/%a.log
#SBATCH --time=01:00:00
#SBATCH --ntasks=1
#SBATCH --cpus-per-task=1
#SBATCH --mem=2G
#SBATCH --partition=general
# 80 cells, 4,000 datasets each, in 5 tasks of 800. Needs S7 and mice. From a copy of the package:
#   mkdir -p logs out && sbatch --array=1-400 dev/sim-mbco-by-treatment.sbatch
source /etc/profile.d/modules.sh; module purge; module load r/4.4.0-ytj2 || exit 1; export OMP_NUM_THREADS=1
i=$((SLURM_ARRAY_TASK_ID-1)); c=$((i/5+1)); s=$((800*(i%5)))
Rscript dev/sim-mbco-by-treatment.R $c $s 800 "out/$c-$s.rds"
