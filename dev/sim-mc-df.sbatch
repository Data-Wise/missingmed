#!/bin/bash
#SBATCH --job-name=mc-df
#SBATCH --partition=general
#SBATCH --account=2016507
#SBATCH --cpus-per-task=1
#SBATCH --mem=4G
#SBATCH --time=03:00:00
#SBATCH --output=logs/%x-%A_%a.out
# Submit from ~/projects/missingmed_mcdf (the folder logs/ must exist).
# Checks:  sbatch --array=1 --cpus-per-task=4 --export=ALL,CHECKS=1 dev/sim-mc-df.sbatch
# Pilot:   ONLY_CELLS=1,10,13,14,18 PARTS=1 REPS=20 SIM_OUT=$PWD/out-pilot sbatch --array=1-5 dev/sim-mc-df.sbatch
# Anchor:  ONLY_CELLS=18,19 sbatch --array=1-20 dev/sim-mc-df.sbatch
# Rest:    sbatch --array=1-170 dev/sim-mc-df.sbatch   (cells 1 to 17, 10 parts each)
# SLURM batch shells are non-login: `module` is undefined until lmod is sourced.
source /etc/profile.d/modules.sh
module load r/4.4.0-ytj2
command -v Rscript >/dev/null || { echo "Rscript not on PATH" >&2; exit 127; }
export R_LIBS="$HOME/Rlib-mcdf${R_LIBS:+:$R_LIBS}"
export SIM_INSTALLED=1 SIM_OUT="${SIM_OUT:-$HOME/projects/missingmed_mcdf/out}"
export OMP_NUM_THREADS=1 OPENBLAS_NUM_THREADS=1
cd "$HOME/projects/missingmed_mcdf" || exit 1
if [ -n "$CHECKS" ]; then exec Rscript dev/sim-mc-df-smoke.R defs 1 2 3 4; fi
exec Rscript dev/sim-mc-df-hopper.R
