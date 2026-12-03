"""Paper F: monthly exposures for the monthly distributed-lag analysis (papers/F/rework_2026-12/analysis_plan_monthly.md,
section 2).

Input: data/derived/hmis/climate_link_unit_month.csv.gz (QC-masked district-months pooled to the 657 link units by area,
pipeline/hmis/perinatal_climate.py), 1981-2021.

For births in calendar month m (primary window April 2012 to February 2020), per link unit:
- anom_l<k>, k = 0..9: temperature anomaly of month m - k = monthly mean daily Tmax minus the unit's 1981-2010 mean for
  that calendar month (column tmax_anom of the input), deg C; k = 0 is the birth month;
- def_l<k>, k = 0..9: rainfall deficit min(SPI-1, 0) of month m - k; SPI-1 is fitted per unit and calendar month on
  1981-2010 with a gamma distribution and a probability mass at zero (pipeline.climate_annual.spi, scale 1);
- anom_p1, anom_p2, def_p1, def_p2: the same in months m + 1 and m + 2 (after the births were reported; placebo);
  anom_p3, anom_p4, def_p3, def_p4: months m + 3 and m + 4 (placebo decay, plan amendment 4);
- tabs_w1: mean daily Tmax (absolute, deg C) over months m - 1 .. m - 3 (NaN unless all three months are present);
- dryclim_any: 1 if any of the 12 deficit months is climatologically rainless (amendment 1 of the plan: a unit's
  calendar month with fewer than 10 non-zero 1981-2010 totals, where SPI-1 is undefined and the deficit is set to 0;
  QC-masked months stay NaN).
A missing input month gives NaN, never 0. The months' calendar seasons are derived from ym in R.

Output: data/derived/hmis/perinatal_monthly_exposure.csv.gz (link_id, ym, then the columns above).

Run from the repository root:  python -m pipeline.hmis.perinatal_monthly
"""
from pathlib import Path

import numpy as np
import pandas as pd

from pipeline import climate_annual as ca
from pipeline.paths import DERIVED

IN_PATH = DERIVED / "hmis" / "climate_link_unit_month.csv.gz"
OUT_PATH = DERIVED / "hmis" / "perinatal_monthly_exposure.csv.gz"
FIRST_YM, LAST_YM = 2012 * 12 + 3, 2020 * 12 + 1          # April 2012 .. February 2020 (ym = 12*year + month - 1)
LAGS = range(10)
LEADS = (1, 2, 3, 4)                 # 3 and 4: amendment 4 (placebo decay)
LEADS_DRYCLIM = (1, 2)              # dryclim_any keeps its original 12-month definition (amendment 1)


def spi1(g: pd.DataFrame) -> np.ndarray:
    idx = pd.PeriodIndex.from_fields(year=g.year, month=g.month, freq="M")
    full = pd.period_range(idx.min(), idx.max(), freq="M")        # contiguous: a missing row is a gap
    s = ca.spi(pd.Series(g.rain_mm.to_numpy(dtype=float), index=idx).reindex(full), 1, ca.BASE)
    return s.reindex(idx).to_numpy()


def build(in_path: Path = IN_PATH, out: Path = OUT_PATH) -> Path:
    c = pd.read_csv(in_path)
    c = c.sort_values(["link_id", "ym"]).reset_index(drop=True)
    c["spi1"] = np.nan
    for _, g in c.groupby("link_id", sort=False):
        c.loc[g.index, "spi1"] = spi1(g)
    c["deficit"] = np.minimum(c.spi1, 0)                           # propagates NaN
    # Amendment 1: a calendar month with < 10 non-zero 1981-2010 totals is climatologically rainless; SPI-1 is
    # undefined there and no deficit is possible, so deficit = 0 (unless the month's rainfall is QC-masked: NaN).
    base = c[c.year.between(*ca.BASE)]
    nz = base.assign(nz=base.rain_mm > 0).groupby(["link_id", "month"]).nz.sum().rename("base_nonzero")
    c = c.merge(nz, left_on=["link_id", "month"], right_index=True, how="left")
    c["dryclim"] = (c.base_nonzero < 10).astype(float)
    fill = (c.dryclim == 1) & c.rain_mm.notna() & c.deficit.isna()
    c.loc[fill, "deficit"] = 0.0
    look = c.set_index(["link_id", "ym"])[["tmax_anom", "deficit", "tmax_mean", "dryclim", "spi1"]]
    births = pd.DataFrame([(u, ym) for u in sorted(c.link_id.unique()) for ym in range(FIRST_YM, LAST_YM + 1)],
                          columns=["link_id", "ym"])

    def at(shift: int, col: str) -> np.ndarray:
        key = pd.MultiIndex.from_arrays([births.link_id, births.ym + shift])
        return look[col].reindex(key).to_numpy()

    out_df = births.copy()
    for k in LAGS:
        out_df[f"anom_l{k}"] = at(-k, "tmax_anom")
    for k in LAGS:
        out_df[f"def_l{k}"] = at(-k, "deficit")
    for k in LEADS:
        out_df[f"anom_p{k}"] = at(k, "tmax_anom")
        out_df[f"def_p{k}"] = at(k, "deficit")
    dry = np.column_stack([at(-k, "dryclim") for k in LAGS] + [at(k, "dryclim") for k in LEADS_DRYCLIM])
    out_df["spi1_l0"] = at(0, "spi1")                    # full SPI-1 of the birth month (amendment 4, item 6)
    out_df["dryclim_any"] = (np.nan_to_num(dry) > 0).any(axis=1).astype(int)      # sensitivity 7
    w1 = np.column_stack([at(-k, "tmax_mean") for k in (1, 2, 3)])
    out_df["tabs_w1"] = np.where(np.isnan(w1).any(axis=1), np.nan, w1.mean(axis=1))
    out_df.to_csv(out, index=False, float_format="%.5g")
    return out


if __name__ == "__main__":
    p = build()
    d = pd.read_csv(p)
    miss = d.drop(columns=["link_id", "ym"]).isna().mean()
    print(f"wrote {p.name}: {len(d):,} unit-months, {d.link_id.nunique()} units; "
          f"missing share: anomaly {miss.filter(like='anom').max():.4f}, deficit {miss.filter(like='def_').max():.4f}, "
          f"tabs_w1 {miss['tabs_w1']:.4f}")
    print(d[["anom_l1", "def_l1", "tabs_w1"]].describe().round(3).to_string())
