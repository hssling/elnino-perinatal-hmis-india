# Paper F: reporting-mechanism test (papers/F/rework_2026-12/analysis_plan_monthly.md, amendment 3, committed 5f39578
# before this script was run). Births reported for month m cannot be caused by temperature anomalies in months m + 1 and
# m + 2; an association therefore indicates that what is recorded for a month varies with the weather while the month's
# report is compiled (facility reports are due by the 5th of the following month).
# Run from <repo>/models:  Rscript F/08_reporting.R
# Writes keys F.m.rep.* to papers/F/rework_2026-12/results_reporting.json. No p-values.

source("F/07_monthly.R")     # m_load, lin, ent_rr, ent_num, M_RHS, A(), M_DIR (main() is not run when sourced)

R_SCRIPT <- "models/F/08_reporting.R"

rep_fit <- function(rows, outcome, id) {
  f <- stats::as.formula(paste(outcome, "~", paste(M_RHS, collapse = " + "), "|", W_FE))
  fit <- fixest::fepois(f, data = rows, vcov = ~unit_id, nthreads = 1L, notes = FALSE)
  list(id = id, coef = stats::coef(fit), vcov = stats::vcov(fit), nobs = stats::nobs(fit))
}

main_rep <- function() {
  m <- m_load()
  rows <- m[included == TRUE & !is.na(lb) & lb > 0]
  e <- list()
  ent <- function(x, desc) {                      # same display as 07_monthly, script field of this file
    r <- ent_rr(x, desc); r$script <- R_SCRIPT; r
  }
  for (out in c("tb", "lb")) {
    f <- rep_fit(rows, out, out)
    lab <- c(tb = "total births reported", lb = "live births reported")[[out]]
    e[[sprintf("F.m.rep.%s.post", out)]] <- ent(lin(f, c("anom_p1", "anom_p2")),
      sprintf("RR of %s for month m per +1 deg C anomaly in months +1 and +2 (after the month), same fixed effects", lab))
    e[[sprintf("F.m.rep.%s.m0_9", out)]] <- ent(lin(f, A(0:9)),
      sprintf("RR of %s for month m per +1 deg C anomaly sustained over months 0-9", lab))
    e[[sprintf("F.m.rep.%s.n", out)]] <- res_entry(f$nobs, fmt_int(f$nobs), R_SCRIPT, sprintf("unit-months, %s model", lab))
  }
  x <- lin(rep_fit(rows, "tb", "tb2"), c("anom_p1", "anom_p2"))
  excl <- x[["lo"]] > 1 || x[["hi"]] < 1
  e[["F.m.rep.rule"]] <- res_entry(excl, if (excl) "reporting varies with the following months' weather" else
    "no evidence of a reporting mechanism in total births", R_SCRIPT,
    "amendment 3 rule: months +1,+2 anomaly RR for total births reported has a 95% CI excluding 1")
  write_results(e, file.path(M_DIR, "results_reporting.json"))
  flog(sprintf("08_reporting: %d entries", length(e)), file = M_LOG)
  invisible(e)
}

if (sys.nframe() == 0L) main_rep()
