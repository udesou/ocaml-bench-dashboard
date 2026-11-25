# Dashboard

## Overview

The Overview shows one comparison at a time:

- *Compare by* selects a view from the run's `experiment.yml` (see [EXPERIMENTS.md](EXPERIMENTS.md)).
- *Variant* selects one of the view's values other than the baseline.
- *Setting* narrows the comparison to one group of matched settings, or keeps all of them.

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

## Statistics

**One benchmark at one setting**

- The change is the ratio of medians over invocations, variant over baseline.
- The invocation range runs from min(variant)/max(baseline) to max(variant)/min(baseline). It describes within-run variability; it is not a confidence interval.
- Non-positive values are invalid and are excluded.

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
