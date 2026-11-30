# Dashboard

## Overview

The Overview shows one comparison at a time:

- *Compare by* selects a view from the run's `experiment.yml` (see [EXPERIMENTS.md](EXPERIMENTS.md)).
- *Variant* selects one of the view's values other than the baseline.
- One select per matched dimension narrows the comparison to the settings with that value, or keeps all of them. Each select offers only the values that exist given the others.

Every section is about that selection:

- **Summary**: the change from baseline to variant for wall time and peak RSS, with the number of benchmarks that are better, neutral or worse.
- **Overall effects**: the change at each matched setting, drawn as:
  - bars, for categorical and boolean views;
  - a curve, over one numeric dimension;
  - a heatmap, over two numeric dimensions.

  Clicking a bar or cell selects that setting.
- **Best observed settings**: each side's fastest and lowest-RSS settings, against its own default. When the sides are values of the view (e.g. two runtimes), there is also a direct comparison: at the defaults, each at its fastest and each at its lowest RSS. This section is shown only when there are at least 3 settings.
- **Notable workloads**: the largest changes in each direction. They can be ranked by aggregate change, by the largest change at any one setting, or by sensitivity to settings. A red **!** marks a benchmark that was not measured in every setting.
- **Space × time**: one point per benchmark, with the wall-time change on one axis and the peak-RSS change on the other.

With fewer than 5 benchmarks, the summary counts settings instead of benchmarks, and *Notable workloads* becomes *Notable configurations*.

## Comparisons

Comparisons shows one benchmark at a time, for the selection made on the Overview (*Compare by*, *Variant* and the setting selects, carried in the URL). Clicking a row of *Notable workloads* opens it.

- **Benchmarks**: every benchmark, grouped by suite, with its change in the primary metrics. A suite with a single benchmark is shown as that benchmark. A red **!** marks invocations excluded as invalid, or settings where it was not measured.
- **Metric profile**: the change in every metric, grouped by Time, Execution, Memory and GC. Each bar is drawn on a log scale, bounded at ×4 unless *Full range* is on. Behind it is the setting range (across settings) or the invocation range (one setting). Bars beyond the bound end in an arrow. Clicking a row selects that metric for the next section.
- **Measurements across configurations**: the selected metric for this benchmark across the view's settings, as absolute values or as changes. An *Axes* select chooses one or two dimensions to plot; the others are held at the values chosen beside it. One dimension gives invocation strips or a curve; two give a heatmap. Excluded invocations are shown as a red ×. Missing heatmap cells are dashed, and their tooltip says why.
- **Any two configurations**: folded; compares two arbitrary configs of the run.

Metrics declared in `experiment.yml` are coloured green or red; the others are grey.

A metric that is invalid on every invocation of a config, for the same reason (e.g. a runtime release's bug), is not shown on either page; a line under the title gives the reason.

## Absolute values

One metric's median per benchmark and configuration, over valid invocations. There is no baseline, no ratio and no aggregate across benchmarks.

- *Columns*: every configuration when there are at most 6, otherwise one varying dimension; the other dimensions are pinned. The default is the first view's dimension. A configuration is labelled by what differs from the dimensions' defaults (e.g. `+flambda`).
- A cell's tooltip gives the invocation count and range. A red **!** marks excluded invocations, and – a configuration that was not measured.
- Clicking a benchmark opens it in Comparisons with the same metric.

Downloads:

- **Run data**: the contract artifacts and `experiment.yml` the dashboard was built from, unchanged, invalid values included. Unzipped into a directory, they rebuild the dashboard with `BENCH_RUN_DIR=<dir> npm run build`.
- **Current table**: the medians shown, in the contract's units, with the configuration's dimensions, invocation counts, a status (`valid`, `partial`, `invalid`, `not_measured`) and the exclusion reasons.

## Statistics

**One benchmark at one setting**

- The change is the ratio of medians over invocations, variant over baseline.
- The invocation range runs from min(variant)/max(baseline) to max(variant)/min(baseline). It describes within-run variability; it is not a confidence interval.
- Values flagged `invalid` by the producer are excluded (see DATA_CONTRACT.md). So are non-positive times and sizes, and negative counts, words and percentages.
- When the baseline is zero, there is no ratio; both values are shown (`0 → x`).
- Percentage metrics (e.g. GC share of CPU time) are compared as a difference of medians in percentage points. They are classed better or worse only when the invocation range is on one side of zero; there is no threshold.

| Class | Change | Invocation range |
|---|---|---|
| better / worse | at least 3% | excludes 1.0 |
| small | under 3% | excludes 1.0 |
| variable | at least 3% | includes 1.0 |
| within threshold | under 3% | includes 1.0 |

**One benchmark across settings**

- The change is the geometric mean over the settings it was measured in, each setting weighted equally.
- It is better (worse) when the change is at least 3% and it is better (worse) in most of those settings.
- Otherwise it is:
  - *mixed*, if the change is at least 3% and some settings are better or worse;
  - *variable*, if the change is at least 3% and no setting is better or worse;
  - *small*, if the change is under 3% but most settings are better or worse;
  - *within threshold*, if none of the above applies.

**Headline**

- The headline is the geometric mean over benchmarks, each weighted equally whatever its coverage.
- *Excluding top 3 contributors* recomputes it without the three largest changes.

**Best observed settings**

- These are geometric means over benchmarks, against the side's default.
- A setting is Pareto-optimal when no other setting of the same side is at least as good on both metrics and better on one.

**Derived metrics**

- IPC is instructions / cycles; *CPU cores used* is CPU time / wall time.
- They are computed per invocation, from inputs measured in that invocation, and are excluded when an input is.

**Colours**

- Heatmap colours follow the log of the change, bounded at the 90th percentile of the changes shown, at most ×2 and at least twice the threshold. Changes beyond the bound are shown in bold and the legend ends in ≤ or ≥.
- Changes within ±3% are grey.

**Coverage**

- An aggregate over settings uses only the settings where the metric is valid, so different metrics of the same benchmark can cover different settings. The profile shows the coverage (e.g. `10/25`) when it is not full. A relation between two metrics with different coverage compares different subsets of settings.
- Likewise, aggregates over benchmarks use the benchmarks measured at each setting. A setting can look best because an expensive benchmark failed there; *Best observed settings* and Pareto results should be read with the coverage in mind.
