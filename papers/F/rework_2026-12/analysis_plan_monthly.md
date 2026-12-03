# Paper F: analysis plan for the monthly distributed-lag analysis (fixed 3 December 2026, before any model below is fitted)

**Why this plan.** Two peer reviewers judged the weekly design to claim more temporal precision than the data allow:
- the outcome is a monthly count;
- gestational age is not recorded;
- Reviewer 1 suggested a monthly distributed lag over the months before the birth month.

They also asked:
- to call the exposure a temperature anomaly;
- to explain associations of warm anomalies in cold months, or present results by season, and justify linearity;
- to define the stillbirth outcome fully;
- to reconsider the interpretation of the post-birth association, given that anomalies persist over time;
- to write more plainly.

This plan answers those points. The data, units, gates and primary window are unchanged; only the timing, the season analysis and the interpretation rules change. The weekly analysis (analysis_plan_weekly.md) is superseded and will not be reported.

## 1. Population and outcome

- Unit-months:
  - the 657 HMIS link units (stable district groups);
  - birth months April 2012 to February 2020;
  - the same validity gates, masks and minimum denominator (20 total births) as before.
- Outcome: stillbirths, with total births (live + still) as the offset.
  - HMIS counts a stillbirth as any pregnancy outcome other than a live birth after 28 completed weeks of pregnancy. The 1,000 g criterion is not applied when weight is unknown (National Health Systems Resource Centre, *Introduction to HMIS*, Service Providers Manual training material; local copy data/raw/hmis/docs/nhsrc_introduction_to_hmis.pdf, SHA-256 7828ee93…).
  - HMIS records counts only: no gestational age, birth weight of the stillborn, or antepartum versus intrapartum timing. The manuscript states this.
- Missing data: shares are reported for each variable. Complete-case analysis is used if the complete-case loss is below 5% of the panel; otherwise multiple imputation (50 imputations).

## 2. Monthly exposures

From `data/derived/hmis/climate_link_unit_month.csv.gz` (QC-masked, area-pooled to link units). For births in calendar month m:
- **Temperature anomaly** in month m − k, k = 0, 1, …, 9. This is the unit's monthly mean daily maximum temperature minus its 1981–2010 mean for that calendar month, in °C.
  - Month 0 is the birth month, which partly precedes the deliveries reported in it.
  - Months 1–9 are the nine calendar months before it.
- **Rainfall deficit** in month m − k, k = 0, …, 9: min(SPI-1, 0), with SPI-1 the 1-month standardised precipitation index.
  - It is fitted for each unit and calendar month to 1981–2010 rainfall: a gamma distribution with a probability mass at zero (`pipeline.climate_annual.spi`, scale 1).
  - Reported per one SPI unit more deficit.
- **Post-birth months (placebo):** the same two exposures in months m + 1 and m + 2, after the births were reported.
- **Absolute temperature** (sensitivity only): the mean daily maximum temperature over months 1–3, in °C.
- Lags are labelled only as "months before the birth month". No gestational week or trimester is assumed, and no term birth is assumed.

## 3. Primary model

- Poisson regression with fixed effects (fixest::fepois):
  - stillbirths ~ anomaly lags 0–9 + deficit lags 0–9 + post-birth anomaly and deficit at months +1 and +2 | link unit + year-month + state × calendar month;
  - offset log(total births);
  - standard errors clustered by link unit.
- **Unconstrained monthly lags:** one coefficient per month, no smoothing, which is the simplest structure the monthly resolution supports.
- **Reported:**
  - month-specific RRs per +1 °C anomaly (and per SPI unit more deficit) in that month;
  - cumulative RRs per +1 °C sustained over months 1–3 (the three months before the birth month), 4–6, 7–9 and 0–9 (sums of the coefficients), with 95% CIs from the cluster-robust covariance;
  - per-SD versions of the months 1–3 and 0–9 cumulative anomaly RRs, using the within-year-month SD of the window-mean anomaly.

## 4. Persistence and the placebo months: interpretation rules fixed now

- **Report persistence:** the within-unit correlation of monthly anomalies at 1, 2 and 3 months apart, after removing year-month and state × calendar-month means.
- **Interpretation:** the post-birth months are in the same model as the pre-birth months, so their coefficients are conditional on the exposures before birth.
  - If a post-birth coefficient's 95% CI excludes 1, the design does not isolate effects of exposure before birth: some time-varying local factor that tracks temperature anomalies (for example reporting, health-service use or other weather) is also associated with reported stillbirths.
  - The text will describe this as a non-causal association that signals bias. It will not call it "confounding" by an unnamed third factor, and will not use it to correct the estimates.
- **Rule for the abstract:** if the months 1–3 anomaly RR and the post-birth anomaly RR are of similar size (each CI includes the other's point estimate), the abstract will say that the design cannot separate an effect of the anomaly before birth from this bias.

## 5. Season of the exposure month (warm anomalies in cold months)

- **Model:** the anomaly is allowed to differ by the calendar season of the month in which it occurred (winter December–February, pre-monsoon summer March–May, monsoon June–September, post-monsoon October–November).
  - For each window W (months 1–3, 4–6, 7–9) and season s, the term is the sum over k in W of anomaly(m − k) × 1[season(m − k) = s]. Month 0 and the deficit stay pooled.
  - Compared with the primary model by AIC.
- **Reported:** RR per +1 °C anomaly for each window × season, and summed over windows (months 1–9) for each season.
- **Season of birth:** results by season of birth are reported as a secondary table: the primary model fitted separately within each season of birth.

## 6. Shape of the association

- **Non-linearity:** the months 1–3 mean anomaly enters as a natural cubic spline (df 3, knots at the 10th, 50th and 90th percentiles), in place of the three linear terms for months 1–3. Other terms are unchanged.
  - Compared with the linear model by AIC.
  - The exposure–response curve (RR relative to an anomaly of 0) is shown with 95% CIs.
- **Absolute temperature (sensitivity):** months 1–3 mean absolute maximum temperature as a natural spline (df 3, same knots rule) in place of the months 1–3 anomaly terms. RR at the 90th and 99th percentiles against the median.

## 7. Sensitivity analyses (no verdicts)

1. Negative binomial (fixest::fenegbin).
2. Link-unit-specific linear trends.
3. Units with near-universal institutional delivery (share ≥ 90% in every financial year).
4. Two-way clustering by link unit and year-month.
5. Inverse probability weighting for inclusion (logistic model on state, financial year, log live births and institutional share; stabilised weights).
6. Without the birth month (lags 1–9 only).

## 8. Unmeasured confounding

E-values for the months 1–3 and 0–9 cumulative anomaly RRs per SD (estimate and CI limit nearer 1).

## 9. El Niño (supplementary)

Pregnancy-mean El Niño and La Niña parts of the ONI (months 1–9), with link unit and state × calendar-month fixed effects and a linear trend (no year-month effects, which would absorb El Niño), errors clustered by year-month. The text states why: El Niño is the main source of year-to-year temperature and rainfall anomalies in India, but it acts nationally, so only this model can estimate its total association.

## 10. Reporting

- RRs with 95% CIs as "(lower, upper)", two decimals.
- No p-values or tests; models compared by AIC.
- The exposure is called "temperature anomaly", never "heat".
- Lag months are "months before the birth month".
- Keys `F.m.*` are written by `models/F/07_monthly.R` to `papers/F/rework_2026-12/results_monthly.json`, with a traceability table. Every analysis in this plan is reported whatever its result.

## Amendment 1 (3 December 2026, after building the exposure table and before any outcome model was fitted)

- **Problem:** SPI-1 cannot be fitted for a unit's calendar month when its 1981–2010 base has fewer than 10 non-zero monthly rainfall totals (the `climate_annual.spi` rule). These climatologically rainless months, mainly December–April in arid units, are 2.2% of unit-months in 2011–2020. Because each analysis row needs 12 deficit months, they would remove 8.1% of rows, beyond the 5% threshold of section 1.
- **Change:** in such months no rainfall deficit is possible relative to the normal (about zero) rainfall, so the deficit is set to 0, not missing.
  - Months whose rainfall was removed by the quality-control masks stay missing (1.5% of rows).
  - Complete-case analysis then applies (section 1).
- **Added sensitivity analysis 7:** exclude rows with any climatologically rainless month among their 12 deficit months.

## Amendment 2 (3 December 2026, before any outcome model was fitted)

- **Problem:** section 6 asks for a natural cubic spline with "df 3" and knots at the 10th, 50th and 90th percentiles. These conflict, because three interior knots give 4 degrees of freedom.
- **Resolution:** the knot locations are kept and the df follows from them. Both splines (months 1–3 mean anomaly; months 1–3 mean absolute temperature) are natural cubic splines with interior knots at the 10th, 50th and 90th percentiles of the analysed rows and boundary knots at the range: df 4.

## Amendment 3 (3 December 2026, after the results above; an additional analysis, labelled as such, fixed before it was run)

- **Question:** the post-birth placebo association (section 4) needs a mechanism. The Ministry's HMIS user guidelines require facilities to report a month's data by the 5th of the following month (districts by the 10th, states by the 20th). A month's counts are therefore compiled and entered during the next month, so the weather of that month could affect what is recorded.
- **Test:** births reported for month m cannot be caused by anomalies in months m + 1 and m + 2.
  - Model: total births reported (tb, no offset) regressed on the same exposures and fixed effects as the primary model, Poisson with errors clustered by unit, on the same rows.
  - Reported: the RR of total births reported per +1 °C anomaly in months +1 and +2 together, and for months 0–9.
  - Repeated for live births reported (lb).
- **Rule, fixed now:** if the months +1 and +2 anomaly RR for total births reported has a 95% CI excluding 1, the text will say that the number of births recorded for a month varies with the weather of the following months, consistent with a reporting mechanism for the placebo association. Otherwise it will say that total births recorded gave no evidence of this mechanism.
- **Labelling:** the manuscript reports this as an additional analysis added after peer review of an earlier version.
- **Code and outputs:** `models/F/08_reporting.R` writes keys `F.m.rep.*` to `papers/F/rework_2026-12/results_reporting.json`.

## Amendment 4 (3 December 2026, after an independent double-blind review of the manuscript; additional analyses fixed before any of them was run)

All are reported as additional analyses. Code: `models/F/09_revision.R`; keys `F.m.rv.*` in `papers/F/rework_2026-12/results_revision.json`.

1. **Placebo decay.** Anomaly and deficit in months +3 and +4 are added to the primary model (exposure table extended; `dryclim_any` keeps its original 12-month definition). A real acute effect leaking into month +1 should give a +1 coefficient that is not matched at +3 and +4. A persistent non-causal factor should give coefficients at +3 and +4 too.
2. **Like-for-like comparison.** The mean per-month log RR before birth (months 1–9) and after birth (months +1, +2), and their difference with a 95% CI, from the primary model. This replaces the window-sum comparison in the text.
3. **Simulation of a known acute effect (power and placebo behaviour).**
   - The stillbirth risk of each unit-month is set to its fitted value from a model with the primary fixed effects only, multiplied by exp(β × the centred mean anomaly of the last week before delivery). This is `heat_w40` of the weekly exposure table: days d − 7 to d − 1 for each day d of the birth month, averaged over the month.
   - β = log(1.07) per +1 °C, the case-crossover estimate for the week before delivery in Kanner et al. 2020; and β = 0.
   - 200 Poisson draws each (seed 20261203). The primary monthly model is fitted to each draw.
   - Reported: the mean RR and the share of draws whose 95% CI excludes 1, for month 0, months 0–9, months 1–3, and the post-birth months +1 and +2.
4. **Less aggressive time control.** State × financial-year fixed effects added to the primary model, an alternative to unit-specific linear trends. Pre-birth and placebo estimates are reported.
5. **Stillbirth-specific recording.**
   - The primary model is fitted separately before and after the April 2017 HMIS format change, and in units with and without near-universal institutional delivery.
   - Placebo and months 1–3 estimates are reported.
   - The births-recorded test (amendment 3) is reported to four decimals, with its 95% CI.
6. **Season and rainfall.** The correlation of monthly anomaly and SPI-1 residuals (year-month and state × calendar-month means removed) is reported by calendar season, 2011–2020.
7. **Model comparison under overdispersion.** The exposure-season model and the months 1–3 spline are compared with their linear counterparts by AIC from negative binomial fits.
8. **Inference.**
   - Months 1–3, months 0–9 and placebo estimates are reported with errors clustered two ways (unit and year-month) and by state.
   - The months 0–9 SD of the window-mean anomaly is reported (already computed as `F.m.desc.sd_m0_9`).
9. **Plausibility gate.** The primary model is refitted with stillbirth counts masked only by the plausibility check restored to their raw values (`sb_raw`). The number of counts affected is reported.

**Deviation from amendment 4, item 9 (3 December 2026, recorded after the first run):** the raw values of stillbirth counts masked by the plausibility check are not retained after the panel stage (`sb` and `sb_raw` are both missing in `perinatal_unit_month.csv.gz` and the model table), so the restoration analysis could not be run without re-parsing the raw HMIS files. The manuscript instead reports the number masked: 242 of the primary-window stillbirth counts (0.4%).
