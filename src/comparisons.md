```js
const measurements = await FileAttachment("data/measurements.json").json();
const manifest = await FileAttachment("data/manifest.json").json();
const experiment = await FileAttachment("data/experiment.json").json();
import * as B from "./components/bench.js";
import * as V from "./components/views.js";
```

```js
const cell = B.index(measurements);
const benches = B.benchmarksOf(measurements);
const ALL_BENCHES = "All benchmarks";
const configs = manifest.configs ?? [];
const cmps = B.comparisons(manifest);
```

# Comparisons

Every view of the experiment, benchmark by benchmark. The [Overview](./index) summarises them.

```js
const metricNames = [...experiment.metrics, ...B.ALL_METRICS.map((m) => m.name).filter((m) => !experiment.metrics.includes(m))];
const metric = view(Inputs.select(metricNames, { label: "Metric", value: metricNames[0] ?? "wall_time", format: B.metricLabel }));
const filter = view(Inputs.text({ label: "Benchmarks", placeholder: "filter by name" }));
```

```js
const shown = benches.filter((b) => !filter || b.includes(filter));
const dark = matchMedia("(prefers-color-scheme: dark)").matches;
for (const v of experiment.compare) {
  const groups = V.viewGroups(experiment, v);
  const rows = V.viewRows(groups, { cell, benches: shown, metric });
  display(html`<h2>${V.viewTitle(experiment, v)}</h2>`);
  if (!rows.length) {
    display(html`<p><em>No data for ${B.metricLabel(metric)} in this view.</em></p>`);
    continue;
  }
  display(V.summaryTable(rows, groups));
  display(V.viewChart(rows, groups, { metric, width, dark }));
}
```

<p class="muted" style="font-size:.85rem;">* Ratio of medians over N invocations. Whiskers show the observed invocation range, min(variant)/max(baseline) to max(variant)/min(baseline): within-run variability, not a confidence interval. Filled dots are changes of at least 3% whose range excludes 1.0; hollow dots are the rest.</p>

<style>
.cfgpick { display: flex; flex-direction: column; gap: 0.4rem; margin: 0.3rem 0; }
.cfgpick-row { display: flex; flex-wrap: wrap; align-items: end; gap: 0.5rem; padding: 0.35rem 0.5rem; border: 1px solid var(--theme-foreground-faintest, #d0d0d0); border-radius: 6px; }
.cfgpick-dims { display: contents; }
.cfgpick-f { display: flex; flex-direction: column; font-size: 0.7rem; gap: 2px; }
.cfgpick-f span { opacity: 0.65; text-transform: none; }
.cfgpick-rm { margin-left: auto; align-self: center; border: none; background: none; cursor: pointer; font-size: 1.1rem; opacity: 0.6; }
.cfgpick-rm:hover { opacity: 1; color: var(--theme-red, #d03b3b); }
.cfgpick-add { align-self: start; font-size: 0.8rem; cursor: pointer; }
</style>

<details>
<summary><strong>Compare any two configs</strong></summary>

Pick a **baseline** and a **comparison**: each is a runtime, plus a value for
each swept parameter if the run has any. Negative Δ is better; thresholds ±1%
warn, ±3% regression/improvement.

```js
const pairMetric = view(Inputs.select(B.ALL_METRICS.map((m) => m.name), {
  label: "Metric", value: "instructions", format: B.metricLabel,
}));
const pairBench = view(Inputs.select([ALL_BENCHES, ...benches], {
  label: "Benchmark", value: ALL_BENCHES,
}));
const dflt = B.defaultPick(configs, cmps);
```

**Baseline**

```js
const baseline = view(B.configPicker(configs, { value: dflt.baseline }));
```

**Compare**

```js
const variant = view(B.configPicker(configs, { value: dflt.variants[0] }));
```

```js
display((() => {
  if (!baseline || !variant)
    return html`<div class="card"><p><em>Pick a baseline and a comparison config.</em></p></div>`;
  if (variant.config_id === baseline.config_id)
    return html`<div class="card"><p><em>Baseline and comparison are the same config — change one.</em></p></div>`;
  const rows = B.interRows(
    { kind: "inter", baseline: { config_id: baseline.config_id },
      variants: [{ config_id: variant.config_id }] },
    { cell, benches: pairBench === ALL_BENCHES ? benches : [pairBench], configs, metric: pairMetric });
  if (!rows.length)
    return html`<div class="card"><p><em>No overlapping data for ${B.metricLabel(pairMetric)}${pairBench === ALL_BENCHES ? "" : ` on ${pairBench}`} between these configs.</em></p></div>`;
  const nImp = rows.filter((r) => r.verdict === "improvement").length;
  const nReg = rows.filter((r) => r.verdict === "regression").length;
  return html`<div>
    <h2>${B.compareTitle(variant, baseline, configs)}</h2>
    <p>${nImp} improvement(s), ${nReg} regression(s) across ${new Set(rows.map((r) => r.benchmark)).size} benchmark(s).</p>
    ${B.deltaChart(rows, pairMetric)}
    <details><summary>Table</summary>${B.deltaTable(rows)}</details>
  </div>`;
})());
```

</details>

---

*See also the [Overview](./index), [Absolute values](./absolute), [Parameter sweeps](./sweep) and [Space × time tradeoff](./tradeoff). Charts are Observable Plot in `src/`.*
