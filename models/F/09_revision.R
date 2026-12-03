# Paper F: additional analyses after an independent double-blind review (papers/F/rework_2026-12/analysis_plan_monthly.md,
# amendment 4, committed 8535a37 before any of these analyses was run).
# Run from <repo>/models:  Rscript F/09_revision.R [--sims=200]
# Writes keys F.m.rv.* to papers/F/rework_2026-12/results_revision.json and tables to papers/F/rework_2026-12/output/rv_*.csv.

source("F/07_monthly.R")     # m_load, lin, ent_rr, ent_num, M_RHS, A(), D(), M_PLACEBO, M_DIR, M_OUT, W_FE, ...

RV_SCRIPT <- "models/F/09_revision.R"
RV_SEED <- 20261203L
fmt4 <- function(x) sprintf("%.4f (95%% CI %.4f, %.4f)", x[["rr"]], x[["lo"]], x[["hi"]])
ent4 <- function(x, desc) res_entry(unname(x[["rr"]]), fmt4(x), RV_SCRIPT,
                                    sprintf("%s; lo=%s hi=%s", desc, trimws(.sig6(x[["lo"]])), trimws(.sig6(x[["hi"]]))))
ent2 <- function(x, desc) { r <- ent_rr(x, desc); r$script <- RV_SCRIPT; r }
num <- function(v, d, desc) res_entry(v, d, RV_SCRIPT, desc)

main_rv <- function(n_sims = 200L) {
  t0 <- Sys.time()
  m <- m_load()
  for (k in 3:4) data.table::set(m, j = paste0("dd_p", k), value = -m[[paste0("def_p", k)]])
  rows <- m[included == TRUE]
  e <- list()
  fit <- function(id, data, rhs, ...) { f <- w_fit(data, rhs, id = id, ...)
    flog(sprintf("rv fit %s: n = %d, AIC %.2f", id, f$nobs, f$aic), file = M_LOG); f }

  # 1. placebo decay (months +3, +4)
  rhs4 <- c(M_RHS, "anom_p3", "anom_p4", "dd_p3", "dd_p4")
  r4 <- rows[stats::complete.cases(rows[, c("anom_p3", "anom_p4", "dd_p3", "dd_p4"), with = FALSE])]
  F4 <- fit("decay", r4, rhs4)
  for (k in 1:4) e[[sprintf("F.m.rv.decay.anom_p%d", k)]] <- ent4(lin(F4, paste0("anom_p", k)),
    sprintf("RR per +1 deg C anomaly in month +%d after the birth month (model with months +1 to +4)", k))
  e[["F.m.rv.decay.m1_3"]] <- ent2(lin(F4, A(1:3)), "months 1-3 anomaly RR in the model with months +1 to +4")
  e[["F.m.rv.decay.n"]] <- num(F4$nobs, fmt_int(F4$nobs), "unit-months, model with months +1 to +4")

  # 2. like-for-like per-month comparison (primary model) and inference variants (item 8)
  P <- fit("primary_rv", rows, M_RHS, extra_vcov = list(cluster2 = ~unit_id + ym_f, state = ~state_unit))
  pre <- A(1:9); post <- c("anom_p1", "anom_p2")
  e[["F.m.rv.permonth.pre"]] <- ent4(lin(P, pre, rep(1 / 9, 9)), "mean per-month RR per +1 deg C, months 1-9 before the birth month")
  e[["F.m.rv.permonth.post"]] <- ent4(lin(P, post, rep(1 / 2, 2)), "mean per-month RR per +1 deg C, months +1 and +2 after")
  e[["F.m.rv.permonth.diff"]] <- ent4(lin(P, c(pre, post), c(rep(1 / 9, 9), rep(-1 / 2, 2))),
    "ratio of the mean per-month RR before birth (months 1-9) to that after birth (months +1, +2)")
  for (v in c("cluster2", "state")) {
    vc <- P$extra_vcov[[v]]
    lab <- c(cluster2 = "errors clustered by unit and year-month", state = "errors clustered by state")[[v]]
    e[[sprintf("F.m.rv.%s.m1_3", v)]] <- ent2(lin(P, A(1:3), vc = vc), paste("months 1-3 anomaly RR,", lab))
    e[[sprintf("F.m.rv.%s.m0_9", v)]] <- ent2(lin(P, A(0:9), vc = vc), paste("months 0-9 anomaly RR,", lab))
    e[[sprintf("F.m.rv.%s.placebo", v)]] <- ent2(lin(P, post, vc = vc), paste("post-birth anomaly RR (months +1, +2),", lab))
  }
  e[["F.m.rv.placebo.def_p12"]] <- ent2(lin(P, c("dd_p1", "dd_p2")), "post-birth rainfall deficit, months +1 and +2 together")
  for (k in 0:9) e[[sprintf("F.m.rv.anom3.l%d", k)]] <- res_entry(unname(lin(P, A(k))[["rr"]]),
    sprintf("%.3f (95%% CI %.3f, %.3f)", lin(P, A(k))[["rr"]], lin(P, A(k))[["lo"]], lin(P, A(k))[["hi"]]), RV_SCRIPT,
    sprintf("month %d anomaly RR, three decimals", k))
  for (k in 0:9) e[[sprintf("F.m.rv.def3.l%d", k)]] <- res_entry(unname(lin(P, D(k))[["rr"]]),
    sprintf("%.3f (95%% CI %.3f, %.3f)", lin(P, D(k))[["rr"]], lin(P, D(k))[["lo"]], lin(P, D(k))[["hi"]]), RV_SCRIPT,
    sprintf("month %d deficit RR, three decimals", k))
  for (p in c("anom_p1", "anom_p2", "dd_p1", "dd_p2")) { x <- lin(P, p)
    e[[sprintf("F.m.rv.p3.%s", p)]] <- res_entry(unname(x[["rr"]]), sprintf("%.3f (95%% CI %.3f, %.3f)", x[["rr"]], x[["lo"]], x[["hi"]]),
                                                 RV_SCRIPT, sprintf("%s RR, three decimals", p)) }

  # 4. state x financial-year fixed effects
  SY <- fit("state_fy", rows, M_RHS, fe = paste(W_FE, "+ state_unit^fy_f"))
  e[["F.m.rv.statefy.m1_3"]] <- ent2(lin(SY, A(1:3)), "months 1-3 anomaly RR with state x financial-year fixed effects")
  e[["F.m.rv.statefy.m0_9"]] <- ent2(lin(SY, A(0:9)), "months 0-9 anomaly RR with state x financial-year fixed effects")
  e[["F.m.rv.statefy.placebo"]] <- ent2(lin(SY, post), "post-birth anomaly RR with state x financial-year fixed effects")

  # 5. stillbirth-specific recording: HMIS format period and institutional delivery
  strata <- list(pre2017 = rows[era_e2 == 0L], post2017 = rows[era_e2 == 1L],
                 inst090 = rows[inst090_all_fy == 1L], inst_lower = rows[!(inst090_all_fy %in% 1L)])
  for (s in names(strata)) {
    f <- fit(paste0("stratum_", s), strata[[s]], M_RHS)
    e[[sprintf("F.m.rv.stratum.%s.m1_3", s)]] <- ent2(lin(f, A(1:3)), paste("months 1-3 anomaly RR, stratum", s))
    e[[sprintf("F.m.rv.stratum.%s.placebo", s)]] <- ent2(lin(f, post), paste("post-birth anomaly RR, stratum", s))
    e[[sprintf("F.m.rv.stratum.%s.n", s)]] <- num(f$nobs, fmt_int(f$nobs), paste("unit-months, stratum", s))
  }
  rr <- rows[!is.na(lb) & lb > 0]
  for (out in c("tb", "lb")) {
    f <- fixest::fepois(stats::as.formula(paste(out, "~", paste(M_RHS, collapse = " + "), "|", W_FE)), data = rr,
                        vcov = ~unit_id, nthreads = 1L, notes = FALSE)
    g <- list(coef = stats::coef(f), vcov = stats::vcov(f))
    e[[sprintf("F.m.rv.rep.%s.post", out)]] <- ent4(lin(g, post), sprintf("RR of %s recorded per +1 deg C anomaly in months +1 and +2", out))
  }

  # 6. anomaly and SPI-1 correlation by calendar season (birth-month values, FE means removed)
  cs <- rows[!is.na(spi1_l0)]
  ra <- stats::resid(fixest::feols(anom_l0 ~ 1 | ym_f + state_unit^moy, data = cs, notes = FALSE))
  rs <- stats::resid(fixest::feols(spi1_l0 ~ 1 | ym_f + state_unit^moy, data = cs, notes = FALSE))
  for (s in W_SEASONS) { sel <- cs$season == s; r <- stats::cor(ra[sel], rs[sel])
    e[[sprintf("F.m.rv.corr_spi.%s", s)]] <- num(r, fmt_num(r, 2), sprintf("correlation of anomaly and SPI-1 residuals, %s", W_SEASON_TEXT[[s]])) }

  # 7. negative binomial AIC comparisons
  sdat <- m_season_data(rows)
  NBp <- fit("nb_primary", rows, M_RHS, family = "negbin")
  NBs <- fit("nb_season", sdat, M_SEASON_RHS, family = "negbin")
  rows2 <- data.table::copy(rows); rows2[, anom_w1 := rowMeans(.SD), .SDcols = A(1:3)]
  sp <- spline_data(rows2, "anom_w1", "aw1")
  NBl <- fit("nb_w1_linear", sp$rows, c(A(0), "anom_w1", A(4:9), D(M_LAGS), M_PLACEBO), family = "negbin")
  NBn <- fit("nb_w1_spline", sp$rows, c(A(0), sp$cols, A(4:9), D(M_LAGS), M_PLACEBO), family = "negbin")
  e[["F.m.rv.nb.aic_season_diff"]] <- num(NBp$aic - NBs$aic, fmt_num(NBp$aic - NBs$aic, 1),
    "negative binomial AIC of the pooled model minus that of the exposure-season model (> 0 favours season-specific terms)")
  e[["F.m.rv.nb.aic_shape_diff"]] <- num(NBl$aic - NBn$aic, fmt_num(NBl$aic - NBn$aic, 1),
    "negative binomial AIC of the linear months 1-3 model minus that of the spline model (> 0 favours the spline)")
  nbs <- lin(NBs, paste0("as_", c("m1_3", "m4_6", "m7_9"), "_winter")); nbm <- lin(NBs, paste0("as_", c("m1_3", "m4_6", "m7_9"), "_monsoon"))
  e[["F.m.rv.nb.season.winter"]] <- ent2(nbs, "negative binomial exposure-season model: winter anomalies, months 1-9")
  e[["F.m.rv.nb.season.monsoon"]] <- ent2(nbm, "negative binomial exposure-season model: monsoon anomalies, months 1-9")

  # 9. plausibility gate: not run. The raw values of the masked counts are not retained after the panel stage
  # (deviation recorded in the plan); the number masked is reported instead.
  e[["F.m.rv.gate.n_masked"]] <- num(sum(m$flag_sb %in% "plausibility"), fmt_int(sum(m$flag_sb %in% "plausibility")),
    "primary-window stillbirth counts masked by the plausibility check")
  e[["F.m.rv.gate.share_masked"]] <- num(mean(m$flag_sb %in% "plausibility"), fmt_pct(mean(m$flag_sb %in% "plausibility"), 1),
    "share of primary-window unit-months whose stillbirth count was masked by the plausibility check")

  # 3. simulation of a known acute effect in the last week before delivery
  wk <- read_weekly_exposure()[, .(link_id, ym, heat_w40)]
  sim <- merge(rows, wk, by = c("link_id", "ym"), all.x = TRUE)[!is.na(heat_w40)]
  base <- fixest::fepois(stats::as.formula(paste("sb ~ 1 |", W_FE)), data = sim, offset = ~log_tb, nthreads = 1L, notes = FALSE)
  sim <- sim[fixest::obs(base)]
  mu0 <- stats::fitted(base); h <- sim$heat_w40 - mean(sim$heat_w40)
  fsim <- function(y) {
    sim[, ysim := y]
    f <- fixest::fepois(stats::as.formula(paste("ysim ~", paste(M_RHS, collapse = " + "), "|", W_FE)), data = sim,
                        offset = ~log_tb, vcov = ~unit_id, nthreads = 1L, notes = FALSE)
    g <- list(coef = stats::coef(f), vcov = stats::vcov(f))
    sapply(list(m0 = A(0), m0_9 = A(0:9), m1_3 = A(1:3), post = post), function(tt) { x <- lin(g, tt); c(x[["rr"]], x[["lo"]] > 1 | x[["hi"]] < 1) })
  }
  set.seed(RV_SEED)
  simres <- data.table::rbindlist(lapply(c(null = 0, acute = log(1.07)), function(b) {
    out <- lapply(seq_len(n_sims), function(i) { y <- stats::rpois(length(mu0), mu0 * exp(b * h)); fsim(y) })
    arr <- simplify2array(out)
    data.table::data.table(beta = b, term = colnames(arr[, , 1]), mean_rr = apply(arr[1, , ], 1, mean),
                           share_ci_excl_1 = apply(arr[2, , ], 1, mean))
  }))
  simres[, scenario := ifelse(beta == 0, "null", "acute")]
  for (i in seq_len(nrow(simres))) { s <- simres[i]
    e[[sprintf("F.m.rv.sim.%s.%s.mean_rr", s$scenario, s$term)]] <- num(s$mean_rr, sprintf("%.3f", s$mean_rr),
      sprintf("simulation (%s; %d draws): mean RR of %s", s$scenario, n_sims, s$term))
    e[[sprintf("F.m.rv.sim.%s.%s.share", s$scenario, s$term)]] <- num(s$share_ci_excl_1, fmt_pct(s$share_ci_excl_1, 0),
      sprintf("simulation (%s; %d draws): share of draws whose 95%% CI for %s excludes 1", s$scenario, n_sims, s$term)) }
  e[["F.m.rv.sim.n_draws"]] <- num(n_sims, fmt_int(n_sims), "Poisson draws per simulation scenario")
  e[["F.m.rv.sim.n"]] <- num(nrow(sim), fmt_int(nrow(sim)), "unit-months in the simulation")
  e[["F.m.rv.sim.sd_w40"]] <- num(stats::sd(h), fmt_num(stats::sd(h), 2), "SD of the last-week anomaly (deg C)")

  data.table::fwrite(simres, file.path(M_OUT, "rv_simulation.csv"))
  write_results(e, file.path(M_DIR, "results_revision.json"))
  flog(sprintf("09_revision: %d entries, %.1f min", length(e), as.numeric(difftime(Sys.time(), t0, units = "mins"))), file = M_LOG)
  invisible(e)
}

if (sys.nframe() == 0L) {
  a <- commandArgs(trailingOnly = TRUE)
  n <- sub("^--sims=", "", grep("^--sims=", a, value = TRUE))
  main_rv(if (length(n)) as.integer(n) else 200L)
}
