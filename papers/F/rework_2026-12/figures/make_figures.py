"""Paper F (monthly analysis): Figures 1 and 2 from the monthly results (models/F/07_monthly.R outputs).

Fig 1. Month-specific risk ratios (95% CI) of stillbirth per +1 deg C temperature anomaly (a) and per one SPI unit more
       rainfall deficit (b), for the nine months before the birth month, the birth month, and the two months after it
       (placebo), from the primary model.
Fig 2. (a) Risk ratio per +1 deg C anomaly by the calendar season in which the anomaly occurred, summed over months 1-9
       before the birth month (exposure-season model); (b) exposure-response of the months 1-3 mean anomaly (natural
       spline, risk ratio against an anomaly of 0, 95% CI band).
Black, grey and marker shapes only, so the figures read in black and white.
Writes Fig1.tif/.png and Fig2.tif/.png (600 dpi, RGB, 174 mm wide) next to this script.

Run from the repository root:  python -I papers/F/rework_2026-12/figures/make_figures.py
"""
import json
import re
from pathlib import Path

import matplotlib

matplotlib.use("Agg")
import matplotlib.pyplot as plt  # noqa: E402
import pandas as pd  # noqa: E402

HERE = Path(__file__).resolve().parent
DIR = HERE.parent
R = json.loads((DIR / "results_monthly.json").read_text(encoding="utf-8"))
W_IN, DPI = 174 / 25.4, 600
plt.rcParams.update({"font.family": "Arial", "font.size": 8, "axes.linewidth": 0.6, "xtick.major.width": 0.6,
                     "ytick.major.width": 0.6})
SEASONS = [("winter", "Winter\n(Dec–Feb)"), ("summer", "Pre-monsoon\nsummer (Mar–May)"),
           ("monsoon", "Monsoon\n(Jun–Sep)"), ("postmonsoon", "Post-monsoon\n(Oct–Nov)")]


def ci(key: str) -> tuple[float, float, float]:
    e = R[key]
    lo, hi = (float(x) for x in re.search(r"lo=\s*([-0-9.eE]+) hi=\s*([-0-9.eE]+)", e["description"]).groups())
    return float(e["value"]), lo, hi


def save(fig, name: str) -> None:
    for ext, kw in (("png", {}), ("tif", {"pil_kwargs": {"compression": "tiff_lzw"}})):
        fig.savefig(HERE / f"{name}.{ext}", dpi=DPI, facecolor="white", bbox_inches="tight", **kw)
    plt.close(fig)
    from PIL import Image
    with Image.open(HERE / f"{name}.tif") as im:
        rgb = im.convert("RGB")
    rgb.save(HERE / f"{name}.tif", dpi=(DPI, DPI), compression="tiff_lzw")


def fig1() -> None:
    curve = pd.read_csv(DIR / "output" / "m_curve.csv")
    fig, axes = plt.subplots(1, 2, figsize=(W_IN, 2.6), sharey=False)
    for ax, (pre, place, label, letter) in zip(axes, [
            ("anom", "anom_p", "Risk ratio per +1 °C temperature anomaly", "a"),
            ("def", "dd_p", "Risk ratio per one SPI unit more rainfall deficit", "b")]):
        xs, rr, lo, hi = [], [], [], []
        for _, r in curve.sort_values("month", ascending=False).iterrows():
            xs.append(-int(r.month)); rr.append(r[f"{pre}_rr"]); lo.append(r[f"{pre}_lo"]); hi.append(r[f"{pre}_hi"])
        ax.vlines(xs, lo, hi, color="black", lw=0.9)
        ax.plot(xs, rr, "o", color="black", ms=3.6)
        for k in (1, 2):
            e, l, h = ci(f"F.m.placebo.{place}{k}")
            ax.vlines(k, l, h, color="0.45", lw=0.9)
            ax.plot(k, e, "s", mfc="white", mec="0.25", ms=3.8)
        ax.axhline(1, color="0.5", lw=0.6, ls=(0, (3, 2)))
        ax.axvline(0.5, color="0.6", lw=0.6)
        ax.set_xticks(list(range(-9, 3)))
        ax.set_xticklabels([str(-x) if x <= 0 else f"+{x}" for x in range(-9, 3)])
        ax.set_xlabel("Month relative to the birth month")
        ax.set_ylabel(label)
        ax.text(1.5, 1.01, "placebo", transform=ax.get_xaxis_transform(), fontsize=7, color="0.3", ha="center", va="bottom")
        ax.text(-0.14, 1.04, letter, transform=ax.transAxes, fontsize=10, fontweight="bold")
        for s in ("top", "right"):
            ax.spines[s].set_visible(False)
    fig.tight_layout(w_pad=2.0)
    save(fig, "Fig1")


def fig2() -> None:
    fig, axes = plt.subplots(1, 2, figsize=(W_IN, 2.8), gridspec_kw={"width_ratios": [1.15, 1]})
    ax = axes[0]
    for i, (s, lab) in enumerate(SEASONS):
        e, l, h = ci(f"F.m.season_exp.{s}.m1_9")
        ax.vlines(i, l, h, color="black", lw=1.0)
        ax.plot(i, e, "o", color="black", ms=4.2)
        for j, w in enumerate(("m1_3", "m4_6", "m7_9")):
            e2, l2, h2 = ci(f"F.m.season_exp.{s}.{w}")
            x = i + 0.17 + 0.09 * j
            ax.vlines(x, l2, h2, color="0.55", lw=0.7)
            ax.plot(x, e2, "^", mfc="white", mec="0.35", ms=2.8)
    ax.axhline(1, color="0.5", lw=0.6, ls=(0, (3, 2)))
    from matplotlib.lines import Line2D
    ax.legend(handles=[Line2D([], [], marker="o", color="black", ls="", ms=4.2, label="Months 1–9"),
                       Line2D([], [], marker="^", mfc="white", mec="0.35", ls="", ms=4, label="Months 1–3, 4–6, 7–9")],
              loc="upper right", frameon=False, fontsize=7, handletextpad=0.3)
    ax.set_xticks(range(len(SEASONS)))
    ax.set_xticklabels([lab for _, lab in SEASONS], fontsize=7)
    ax.set_xlim(-0.4, len(SEASONS) - 0.4)
    ax.set_ylabel("Risk ratio per +1 °C anomaly")
    ax.set_xlabel("Calendar season in which the anomaly occurred")
    ax.text(-0.16, 1.04, "a", transform=ax.transAxes, fontsize=10, fontweight="bold")
    ax = axes[1]
    sh = pd.read_csv(DIR / "output" / "m_shape.csv")
    ex = pd.read_csv(DIR.parents[2] / "data" / "derived" / "hmis" / "perinatal_monthly_exposure.csv.gz",
                     usecols=["anom_l1", "anom_l2", "anom_l3"])
    w1 = ex.mean(axis=1)
    w1 = w1[(w1 >= sh.x.min()) & (w1 <= sh.x.max())]
    axh = ax.twinx()                                  # distribution of the exposure (histogram strip)
    axh.hist(w1, bins=40, color="0.75", alpha=0.6)
    axh.set_ylim(0, axh.get_ylim()[1] * 5)
    axh.set_yticks([])
    for s in ("top", "right"):
        axh.spines[s].set_visible(False)
    ax.set_zorder(axh.get_zorder() + 1)
    ax.patch.set_visible(False)
    ax.fill_between(sh.x, sh.lo, sh.hi, color="0.85", lw=0)
    ax.plot(sh.x, sh.rr, color="black", lw=1.2)
    ax.axhline(1, color="0.5", lw=0.6, ls=(0, (3, 2)))
    ax.axvline(0, color="0.6", lw=0.6)
    ax.set_xlabel("Mean anomaly, months 1–3 before the birth month (°C)")
    ax.set_ylabel("Risk ratio (reference: anomaly 0 °C)")
    ax.text(-0.16, 1.04, "b", transform=ax.transAxes, fontsize=10, fontweight="bold")
    for a in axes:
        for s in ("top", "right"):
            a.spines[s].set_visible(False)
    fig.tight_layout(w_pad=2.0)
    save(fig, "Fig2")


if __name__ == "__main__":
    fig1()
    fig2()
    print("wrote Fig1 and Fig2 (.tif, .png)")
