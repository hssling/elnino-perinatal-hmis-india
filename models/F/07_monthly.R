# Paper F: monthly distributed-lag analysis (papers/F/rework_2026-12/analysis_plan_monthly.md, committed 4424cf9, with
# amendments 1 (6c5c24e) and 2 (ca19893), all before any model here was fitted).
# Run from <repo>/models:  Rscript F/07_monthly.R
# Inputs: data/derived/hmis/perinatal_model.csv.gz (primary window), perinatal_monthly_exposure.csv.gz
# (pipeline/hmis/perinatal_monthly.py), climate_link_unit_month.csv.gz (persistence). Outputs: keys F.m.* in
# papers/F/rework_2026-12/results_monthly.json and aggregate tables in papers/F/rework_2026-12/output/. No p-values.

source("common/R/load.R")
source("F/R/common_f.R")
source("F/R/weekly_f.R")      # w_fit, w_ipw, stabilised_weights, evalue_rr/ci, fmt_w_ci, season_of, W_FE, W_FE_TREND

M_SCRIPT <- "models/F/07_monthly.R"
M_DIR <- file.path(PAPER_F, "rework_2026-12")
M_OUT <- file.path(M_DIR, "output")
M_LOG <- "07_monthly.log"
M_EXPOSURE_CSV <- file.path(REPO_ROOT, "data", "derived", "hmis", "perinatal_monthly_exposure.csv.gz")
M_CLIMATE_CSV <- file.path(REPO_ROOT, "data", "derived", "hmis", "climate_link_unit_month.csv.gz")
M_LAGS <- 0:9
M_WIN <- list(m1_3 = 1:3, m4_6 = 4:6, m7_9 = 7:9, m0_9 = 0:9)
M_WIN_TEXT <- c(m1_3 = "months 1-3 before the birth month", m4_6 = "months 4-6", m7_9 = "months 7-9",
                m0_9 = "the birth month and the nine months before it")
A <- function(k) paste0("anom_l", k)
D <- function(k) paste0("dd_l", k)          # dd = -min(SPI-1, 0): one unit more deficit (positive = drier)
M_PLACEBO <- c("anom_p1", "anom_p2", "dd_p1", "dd_p2")
M_RHS <- c(A(M_LAGS), D(M_LAGS), M_PLACEBO)

# ------------------------------------------------------------------ data
m_load <- function() {
  d <- read_perinatal_model("primary")
  ex <- .w_fread(M_EXPOSURE_CSV)
  m <- merge(d, ex, by = c("link_id", "ym"), all.x = TRUE, sort = FALSE)
  for (k in M_LAGS) data.table::set(m, j = D(k), value = -m[[paste0("def_l", k)]])
  for (k in 1:2) data.table::set(m, j = paste0("dd_p", k), value = -m[[paste0("def_p", k)]])
  m[, season := season_of(moy)]
  m[, fy_f := factor(fy)]
  m[, ok_gate := !(excluded_sb %in% 1L)]
  m[, ok_outcome := !is.na(sb) & !is.na(tb) & is.finite(log_tb)]
  m[, ok_denom := !(small_denom_sb %in% 1L) & !is.na(tb) & tb >= 20]
  m[, ok_exposure := stats::complete.cases(m[, M_RHS, with = FALSE])]
  m[, eligible := ok_gate & ok_outcome & ok_denom]
  m[, included := eligible & ok_exposure]
  data.table::setorder(m, unit_id, ym)
  m[]
}

# ------------------------------------------------------------------ arithmetic on a fit
lin <- function(fit, terms, weights = rep(1, length(terms)), vc = NULL) {
  V <- if (is.null(vc)) fit$vcov else vc
  b <- fit$coef[terms]; V <- V[terms, terms, drop = FALSE]
  est <- sum(weights * b); se <- sqrt(as.numeric(t(weights) %*% V %*% weights))
  c(log = est, se = se, rr = exp(est), lo = exp(est - W_Z * se), hi = exp(est + W_Z * se))
}
ent_rr <- function(x, desc) res_entry(unname(x["rr"]), fmt_w_ci(x["rr"], x["lo"], x["hi"]), M_SCRIPT,
                                      sprintf("%s; lo=%s hi=%s", desc, trimws(.sig6(x["lo"])), trimws(.sig6(x["hi"]))))
ent_num <- function(v, display, desc) res_entry(v, display, M_SCRIPT, desc)

# within-year-month SD of a window-mean variable (the per-SD scale)
sd_within <- function(rows, cols) {
  x <- rowMeans(as.matrix(rows[, cols, with = FALSE]))
  stats::sd(x - stats::ave(x, rows$ym_f))
}

# ------------------------------------------------------------------ models
m_season_data <- function(rows) {
  rows <- data.table::copy(rows)
  for (w in c("m1_3", "m4_6", "m7_9")) for (s in W_SEASONS) {
    v <- 0
    for (k in M_WIN[[w]]) v <- v + rows[[A(k)]] * (season_of(((rows$ym - k) %% 12) + 1) == s)
    data.table::set(rows, j = paste0("as_", w, "_", s), value = as.numeric(v))
  }
  rows[]
}
M_SEASON_RHS <- c(A(0), as.vector(outer(c("m1_3", "m4_6", "m7_9"), W_SEASONS, function(w, s) paste0("as_", w, "_", s))),
                  D(M_LAGS), M_PLACEBO)

spline_data <- function(rows, var, name) {
  rows <- data.table::copy(rows)
  x <- rows[[var]]
  kn <- stats::quantile(x, c(0.10, 0.50, 0.90), names = FALSE)
  bk <- range(x)
  B <- splines::ns(x, knots = kn, Boundary.knots = bk)
  for (j in seq_len(ncol(B))) data.table::set(rows, j = paste0(name, "_s", j), value = B[, j])
  list(rows = rows, knots = kn, bk = bk, cols = paste0(name, "_s", seq_len(ncol(B))))
}
spline_rr <- function(fit, sp, at, ref) {
  Bx <- splines::ns(c(at, ref), knots = sp$knots, Boundary.knots = sp$bk)
  out <- lapply(seq_along(at), function(i) lin(fit, sp$cols, Bx[i, ] - Bx[length(at) + 1, ]))
  data.table::data.table(x = at, rr = vapply(out, `[[`, 0, "rr"), lo = vapply(out, `[[`, 0, "lo"),
                         hi = vapply(out, `[[`, 0, "hi"))
}

persistence <- function(units) {
  c <- .w_fread(M_CLIMATE_CSV)[year >= 2011L & year <= 2020L]
  c <- merge(c, units, by = "link_id")
  c[, `:=`(ym_f = factor(ym), sm = interaction(state_unit, month, drop = TRUE))]
  f <- fixest::feols(tmax_anom ~ 1 | ym_f + sm, data = c, notes = FALSE)
  c[, r := stats::resid(f)]
  data.table::setorder(c, link_id, ym)
  vapply(1:3, function(h) {
    c[, lagr := data.table::shift(r, h), by = link_id]
    c[, lagym := data.table::shift(ym, h), by = link_id]
    x <- c[!is.na(lagr) & ym - lagym == h]
    stats::cor(x$r, x$lagr)
  }, 0)
}

# ------------------------------------------------------------------ main
main <- function() {
  t0 <- Sys.time()
  m <- m_load()
  rows <- m[included == TRUE]
  e <- list()
  # flow and missingness
  flow <- c(panel = nrow(m), gate = sum(!m$ok_gate), outcome = sum(m$ok_gate & !m$ok_outcome),
            denom = sum(m$ok_gate & m$ok_outcome & !m$ok_denom), eligible = sum(m$eligible),
            exposure = sum(m$eligible & !m$ok_exposure), included = nrow(rows))
  for (k in names(flow)) e[[paste0("F.m.flow.", k)]] <- ent_num(flow[[k]], fmt_int(flow[[k]]), paste("unit-months:", k))
  cc <- 1 - nrow(rows) / nrow(m)
  e[["F.m.flow.loss_share"]] <- ent_num(cc, fmt_w_pct(cc), "share of panel unit-months not analysed")
  if ((sum(m$eligible & !m$ok_exposure) / nrow(m)) >= W_MI_THRESHOLD)
    stop("07_monthly: exposure complete-case loss >= 5% of the panel: the plan requires multiple imputation", call. = FALSE)
  e[["F.m.flow.units"]] <- ent_num(data.table::uniqueN(rows$link_id), fmt_int(data.table::uniqueN(rows$link_id)), "link units analysed")
  births <- sum(rows$tb); sbs <- sum(rows$sb)
  e[["F.m.desc.births"]] <- ent_num(births, fmt_int(births), "total births in analysed unit-months")
  e[["F.m.desc.stillbirths"]] <- ent_num(sbs, fmt_int(sbs), "stillbirths in analysed unit-months")
  e[["F.m.desc.rate"]] <- ent_num(1000 * sbs / births, fmt_num(1000 * sbs / births, 1), "stillbirths per 1,000 total births")
  sd13 <- sd_within(rows, A(1:3)); sd09 <- sd_within(rows, A(0:9))
  e[["F.m.desc.sd_m1_3"]] <- ent_num(sd13, fmt_num(sd13, 2), "within-year-month SD of the months 1-3 mean anomaly (deg C)")
  e[["F.m.desc.sd_m0_9"]] <- ent_num(sd09, fmt_num(sd09, 2), "within-year-month SD of the months 0-9 mean anomaly (deg C)")

  # persistence of anomalies (section 4)
  pc <- persistence(unique(m[, .(link_id, state_unit)]))
  for (h in 1:3) e[[sprintf("F.m.persist.lag%d", h)]] <- ent_num(pc[h], fmt_num(pc[h], 2),
    sprintf("within-unit correlation of monthly anomaly residuals %d month(s) apart (year-month and state x calendar-month removed)", h))

  fits <- list()
  fit <- function(id, data, rhs, ...) { f <- w_fit(data, rhs, id = id, ...); fits[[id]] <<- f
    flog(sprintf("fit %s: n = %d, AIC %.2f, %.1f s", id, f$nobs, f$aic, f$seconds), file = M_LOG); f }

  # primary (section 3)
  P <- fit("primary", rows, M_RHS, extra_vcov = list(cluster2 = ~unit_id + ym_f))
  e[["F.m.n"]] <- ent_num(P$nobs, fmt_int(P$nobs), "unit-months in the primary model")
  curve <- data.table::rbindlist(lapply(M_LAGS, function(k) {
    a <- lin(P, A(k)); d <- lin(P, D(k))
    data.table::data.table(month = k, anom_rr = a[["rr"]], anom_lo = a[["lo"]], anom_hi = a[["hi"]],
                           def_rr = d[["rr"]], def_lo = d[["lo"]], def_hi = d[["hi"]])
  }))
  for (k in M_LAGS) {
    e[[sprintf("F.m.anom.l%d", k)]] <- ent_rr(lin(P, A(k)), sprintf("RR per +1 deg C anomaly in month %d before the birth month", k))
    e[[sprintf("F.m.def.l%d", k)]] <- ent_rr(lin(P, D(k)), sprintf("RR per one SPI unit more deficit in month %d before the birth month", k))
  }
  for (w in names(M_WIN)) {
    e[[paste0("F.m.anom.", w)]] <- ent_rr(lin(P, A(M_WIN[[w]])), paste("cumulative RR per +1 deg C anomaly sustained over", M_WIN_TEXT[[w]]))
    e[[paste0("F.m.def.", w)]] <- ent_rr(lin(P, D(M_WIN[[w]])), paste("cumulative RR per one SPI unit more deficit sustained over", M_WIN_TEXT[[w]]))
  }
  for (p in M_PLACEBO) e[[paste0("F.m.placebo.", p)]] <- ent_rr(lin(P, p), paste("post-birth placebo RR:", p))
  e[["F.m.placebo.anom_p12"]] <- ent_rr(lin(P, c("anom_p1", "anom_p2")), "post-birth anomaly, months +1 and +2 together (per +1 deg C sustained)")
  # per-SD and E-values (section 8)
  for (w in c("m1_3", "m0_9")) {
    s <- if (w == "m1_3") sd13 else sd09
    x <- lin(P, A(M_WIN[[w]]), rep(s, length(M_WIN[[w]])))
    e[[paste0("F.m.anom.", w, ".per_sd")]] <- ent_rr(x, paste("cumulative anomaly RR per within-year-month SD,", M_WIN_TEXT[[w]]))
    ev <- evalue_rr(x[["rr"]]); evc <- evalue_ci(x[["rr"]], x[["lo"]], x[["hi"]])
    e[[paste0("F.m.evalue.", w)]] <- ent_num(ev, sprintf("%s (%s)", fmt_num(ev, 2), fmt_num(evc, 2)),
                                             paste("E-value for the per-SD anomaly RR (estimate (CI limit)),", M_WIN_TEXT[[w]]))
  }
  # abstract rule of section 4
  a13 <- lin(P, A(1:3)); pl <- lin(P, c("anom_p1", "anom_p2"))
  similar <- (a13[["lo"]] <= pl[["rr"]] && pl[["rr"]] <= a13[["hi"]]) && (pl[["lo"]] <= a13[["rr"]] && a13[["rr"]] <= pl[["hi"]])
  e[["F.m.rule.placebo_similar"]] <- ent_num(similar, if (similar) "similar" else "not similar",
    "plan section 4: months 1-3 anomaly RR and post-birth anomaly RR (months +1,+2) of similar size (each CI covers the other's estimate)")

  # season of the exposure month (section 5)
  S <- fit("season_exposure", m_season_data(rows), M_SEASON_RHS)
  sea <- data.table::rbindlist(lapply(W_SEASONS, function(s) {
    data.table::rbindlist(lapply(c("m1_3", "m4_6", "m7_9"), function(w) {
      x <- lin(S, paste0("as_", w, "_", s)); data.table::data.table(season = s, window = w, rr = x[["rr"]], lo = x[["lo"]], hi = x[["hi"]])
    }))
  }))
  for (s in W_SEASONS) {
    for (w in c("m1_3", "m4_6", "m7_9"))
      e[[sprintf("F.m.season_exp.%s.%s", s, w)]] <- ent_rr(lin(S, paste0("as_", w, "_", s)),
        sprintf("RR per +1 deg C anomaly occurring in %s, %s", W_SEASON_TEXT[[s]], M_WIN_TEXT[[w]]))
    e[[sprintf("F.m.season_exp.%s.m1_9", s)]] <- ent_rr(lin(S, paste0("as_", c("m1_3", "m4_6", "m7_9"), "_", s)),
      sprintf("RR per +1 deg C anomaly occurring in %s, summed over months 1-9", W_SEASON_TEXT[[s]]))
  }
  e[["F.m.aic.primary"]] <- ent_num(P$aic, fmt_num(P$aic, 1), "AIC, primary model")
  e[["F.m.aic.season_exp"]] <- ent_num(S$aic, fmt_num(S$aic, 1), "AIC, exposure-season model (same rows)")
  e[["F.m.aic.season_exp_diff"]] <- ent_num(P$aic - S$aic, fmt_num(P$aic - S$aic, 1), "AIC of primary minus AIC of exposure-season model (> 0 favours season-specific terms)")
  # season of birth (secondary table)
  sob <- data.table::rbindlist(lapply(W_SEASONS, function(s) {
    f <- fit(paste0("sob_", s), rows[season == s], M_RHS); x <- lin(f, A(1:3)); y <- lin(f, A(0:9))
    e[[sprintf("F.m.season_birth.%s.m1_3", s)]] <<- ent_rr(x, sprintf("births in %s: cumulative anomaly RR months 1-3", W_SEASON_TEXT[[s]]))
    e[[sprintf("F.m.season_birth.%s.m0_9", s)]] <<- ent_rr(y, sprintf("births in %s: cumulative anomaly RR months 0-9", W_SEASON_TEXT[[s]]))
    e[[sprintf("F.m.season_birth.%s.n", s)]] <<- ent_num(f$nobs, fmt_int(f$nobs), sprintf("unit-months, births in %s", W_SEASON_TEXT[[s]]))
    data.table::data.table(season = s, m1_3_rr = x[["rr"]], m1_3_lo = x[["lo"]], m1_3_hi = x[["hi"]], n = f$nobs)
  }))

  # shape (section 6, amendment 2)
  rows[, anom_w1 := rowMeans(.SD), .SDcols = A(1:3)]
  sp <- spline_data(rows, "anom_w1", "aw1")
  rhs_sp <- c(A(0), sp$cols, A(4:9), D(M_LAGS), M_PLACEBO)
  rhs_lin <- c(A(0), "anom_w1", A(4:9), D(M_LAGS), M_PLACEBO)
  L <- fit("w1_linear", sp$rows, rhs_lin); N <- fit("w1_spline", sp$rows, rhs_sp)
  e[["F.m.shape.aic_diff"]] <- ent_num(L$aic - N$aic, fmt_num(L$aic - N$aic, 1),
    "AIC of the linear months 1-3 mean-anomaly model minus AIC of the spline model (> 0 favours the spline)")
  q <- stats::quantile(rows$anom_w1, c(0.05, 0.25, 0.75, 0.95), names = FALSE)
  shp <- spline_rr(N, sp, seq(q[1], q[4], length.out = 41), 0)
  for (i in c(1, 4)) { x <- spline_rr(N, sp, q[i], 0)
    e[[sprintf("F.m.shape.rr_p%02d", c(5, 25, 75, 95)[i])]] <- ent_rr(c(rr = x$rr, lo = x$lo, hi = x$hi),
      sprintf("spline RR at the %dth percentile of the months 1-3 mean anomaly (%.2f deg C) vs 0", c(5, 25, 75, 95)[i], q[i])) }
  rows[, tabs := tabs_w1]
  sa <- spline_data(rows, "tabs", "tab")
  Ab <- fit("w1_absolute", sa$rows, c(A(0), sa$cols, A(4:9), D(M_LAGS), M_PLACEBO))
  qa <- stats::quantile(rows$tabs_w1, c(0.50, 0.90, 0.99), names = FALSE)
  for (j in 2:3) { x <- spline_rr(Ab, sa, qa[j], qa[1])
    e[[sprintf("F.m.abs.rr_p%d", c(50, 90, 99)[j])]] <- ent_rr(c(rr = x$rr, lo = x$lo, hi = x$hi),
      sprintf("RR at the %dth percentile of months 1-3 mean absolute Tmax (%.1f deg C) vs the median (%.1f deg C)", c(50, 90, 99)[j], qa[j], qa[1])) }

  # sensitivity analyses (section 7, amendment 1)
  sens <- list(negbin = function() fit("negbin", rows, M_RHS, family = "negbin"),
               trend = function() fit("trend", rows, M_RHS, fe = W_FE_TREND),
               inst090 = function() fit("inst090", rows[inst090_all_fy == 1L], M_RHS),
               no_birth_month = function() fit("no_birth_month", rows, setdiff(M_RHS, c(A(0), D(0)))),
               dryclim = function() fit("dryclim", rows[dryclim_any == 0L], M_RHS))
  ipw <- w_ipw(m)
  rows_w <- data.table::copy(rows); rows_w[, sw := ipw$sw[m$included]]
  sens$ipw <- function() fit("ipw", rows_w, M_RHS, weights = ~sw)
  sres <- data.table::rbindlist(lapply(names(sens), function(s) {
    f <- sens[[s]](); w13 <- if (s == "no_birth_month") A(1:3) else A(1:3)
    x <- lin(f, w13); y <- lin(f, if (s == "no_birth_month") A(1:9) else A(0:9)); z <- lin(f, c("anom_p1", "anom_p2"))
    e[[sprintf("F.m.sens.%s.m1_3", s)]] <<- ent_rr(x, paste("sensitivity", s, ": anomaly RR months 1-3"))
    e[[sprintf("F.m.sens.%s.m0_9", s)]] <<- ent_rr(y, paste("sensitivity", s, ": anomaly RR months 0-9 (1-9 without the birth month)"))
    e[[sprintf("F.m.sens.%s.placebo", s)]] <<- ent_rr(z, paste("sensitivity", s, ": post-birth anomaly RR months +1,+2"))
    e[[sprintf("F.m.sens.%s.n", s)]] <<- ent_num(f$nobs, fmt_int(f$nobs), paste("sensitivity", s, ": unit-months"))
    data.table::data.table(analysis = s, m1_3 = fmt_w_ci(x[["rr"]], x[["lo"]], x[["hi"]]),
                           m0_9 = fmt_w_ci(y[["rr"]], y[["lo"]], y[["hi"]]), placebo = fmt_w_ci(z[["rr"]], z[["lo"]], z[["hi"]]), n = f$nobs)
  }))
  c2 <- lin(P, A(1:3), vc = P$extra_vcov$cluster2); c2b <- lin(P, A(0:9), vc = P$extra_vcov$cluster2)
  e[["F.m.sens.cluster2.m1_3"]] <- ent_rr(c2, "sensitivity cluster2: anomaly RR months 1-3, two-way clustered")
  e[["F.m.sens.cluster2.m0_9"]] <- ent_rr(c2b, "sensitivity cluster2: anomaly RR months 0-9, two-way clustered")

  # El Nino (section 9)
  en <- rows[!is.na(en_gest) & !is.na(ln_gest)]
  E <- fit("enso", en, c("en_gest", "ln_gest", "t_c"), fe = "unit_id + state_unit^moy", cluster = ~ym_f)
  e[["F.m.enso.en"]] <- ent_rr(lin(E, "en_gest"), "RR per +1 deg C of the El Nino part of the ONI, pregnancy mean")
  e[["F.m.enso.ln"]] <- ent_rr(lin(E, "ln_gest"), "RR per 1 deg C of the La Nina part (cooler), pregnancy mean")
  e[["F.m.enso.n"]] <- ent_num(E$nobs, fmt_int(E$nobs), "unit-months, El Nino model")

  dir.create(M_OUT, showWarnings = FALSE, recursive = TRUE)
  data.table::fwrite(curve, file.path(M_OUT, "m_curve.csv"))
  data.table::fwrite(sea, file.path(M_OUT, "m_season_exposure.csv"))
  data.table::fwrite(sob, file.path(M_OUT, "m_season_birth.csv"))
  data.table::fwrite(shp, file.path(M_OUT, "m_shape.csv"))
  data.table::fwrite(sres, file.path(M_OUT, "m_sensitivity.csv"))
  data.table::fwrite(data.table::data.table(step = names(flow), n = unname(flow)), file.path(M_OUT, "m_flow.csv"))
  write_results(e, file.path(M_DIR, "results_monthly.json"))
  flog(sprintf("07_monthly: %d entries, %.1f min", length(e), as.numeric(difftime(Sys.time(), t0, units = "mins"))), file = M_LOG)
  invisible(e)
}

if (sys.nframe() == 0L) main()
