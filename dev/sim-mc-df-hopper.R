# One SLURM array task of the Monte Carlo interval simulation, issue #160
# (docs/specs/PLAN-mc-interval-df-2026-12-26.md). Task t -> cell
# (t - 1) %/% PARTS + 1, part (t - 1) %% PARTS. Single core.
# Env: SIM_OUT (output dir), PARTS (default 10), REPS (per cell, default 10000),
#      ONLY_CELLS (optional comma list; task t then maps into that list).
source("dev/sim-mc-df-lib.R")
out <- Sys.getenv("SIM_OUT", "sim-out-mc-df"); dir.create(out, showWarnings = FALSE, recursive = TRUE)
parts <- as.integer(Sys.getenv("PARTS", "10")); reps <- as.integer(Sys.getenv("REPS", "10000"))
cells <- mc_cells_ready()
only <- Sys.getenv("ONLY_CELLS", "")
pick <- if (nzchar(only)) as.integer(strsplit(only, ",")[[1]]) else seq_len(nrow(cells))
t <- as.integer(Sys.getenv("SLURM_ARRAY_TASK_ID", "1"))
stopifnot(t >= 1, t <= length(pick) * parts, !anyNA(pick), pick %in% cells$cell)
ci <- pick[(t - 1) %/% parts + 1]; k <- (t - 1) %% parts
cl <- cells[ci, ]
idx <- split(seq_len(reps), rep_len(seq_len(parts), reps))[[k + 1]]
t0 <- Sys.time()
r <- lapply(idx, function(s) tryCatch(mc_one(cl, mc_seed(ci, s)), error = function(e) conditionMessage(e)))
ok <- vapply(r, is.numeric, NA)
res <- if (any(ok)) do.call(rbind, r[ok])
secs <- as.numeric(difftime(Sys.time(), t0, units = "secs"))
f <- file.path(out, sprintf("cell%02d_part%02d.rds", ci, k))
saveRDS(list(cl = cl, part = k, reps = length(idx), rep = idx[ok], res = res,
  errors = data.frame(rep = idx[!ok], message = as.character(unlist(r[!ok]))),
  versions = vapply(c("mice", "missingmed", "medfit", "RMediation"), function(p) {
    tryCatch(format(utils::packageVersion(p)), error = function(e) "none")
  }, ""), R = R.version.string, secs = secs), paste0(f, ".tmp"))
file.rename(paste0(f, ".tmp"), f)
cat(sprintf("task %d: cell %d %s n=%d part %d reps=%d errors=%d NA=%d [%.0fs]\n",
  t, ci, cl$block, cl$n, k, length(idx), sum(!ok), sum(is.na(res)), secs))
