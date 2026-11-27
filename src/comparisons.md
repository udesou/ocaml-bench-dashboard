---
toc: false
---

```js
const measurements = await FileAttachment("data/measurements.json").json();
const manifest = await FileAttachment("data/manifest.json").json();
const experiment = await FileAttachment("data/experiment.json").json();
import * as B from "./components/bench.js";
import * as O from "./components/overview.js";
import * as V from "./components/views.js";
import * as W from "./components/workload.js";
```

```js
const cell = B.index(measurements);
const inv = W.invocations(measurements);
const benches = B.benchmarksOf(measurements);
const ALL_BENCHES = "All benchmarks";
const configs = manifest.configs ?? [];
const cmps = B.comparisons(manifest);
const m = O.model(experiment, cell, benches);
const suites = new Map((manifest.benchmarks ?? []).map((b) => [b.name, b.suite]));
const suiteOf = (b) => suites.get(b) ?? "";
const measured = new Set(measurements.flatMap((r) => r.metrics.filter((x) => !x.invalid).map((x) => x.name)));
const metricsShown = W.GROUPS.flatMap(([, ks]) => ks).filter((k) => ["ipc", "cores"].includes(k) ? (k === "ipc" ? measured.has("instructions") && measured.has("cycles") : measured.has("cpu_time") && measured.has("wall_time")) : measured.has(k));
const objectives = (experiment.metrics?.length ? experiment.metrics : [O.WALL, O.RSS]).filter((k) => measured.has(k));
const fromURL = W.readURL(m);
const whole = B.wholeMetric(measurements);
const fl = B.flagged(measurements, whole);
const notes = (b, cfgs) => B.flagNotes(fl, b, cfgs);
```

<link rel="stylesheet" href="./ov.css">

# Comparisons

<div class="ov-question">${experiment.title ?? ""}</div>

```js
if (whole.size) display(html`<div>${O.wholeNote(whole)}</div>`);
```

```js
const vi = view(Inputs.radio(m.map((_, i) => i), { format: (i) => m[i].title, value: fromURL.vi, label: "Compare by" }));
```

```js
const sel = Mutable(null);
const setSel = (s) => (sel.value = s);
const bench = Mutable(benches.includes(fromURL.bench) ? fromURL.bench : null);
const setBench = (b) => (bench.value = b);
```

```js
{
  const d = O.defaultSelection(m, vi);
  setSel(vi === fromURL.vi && fromURL.variant ? { vi, variant: fromURL.variant, group: fromURL.group ?? (m[vi].groups.length === 1 ? m[vi].groups[0].key : null) } : d);
}
```

```js
const v = sel && sel.vi === vi ? m[vi] : null;
const cs = v ? v.cmps.filter((c) => c.variantLabel === sel.variant && (sel.group == null || c.groupKey === sel.group)) : [];
if (v && bench == null) {
  const rows = O.selected(m, sel)[O.WALL].rows;
  setBench(rows.length ? rows.reduce((a, b) => (Math.abs(Math.log(b.ratio)) > Math.abs(Math.log(a.ratio)) ? b : a)).benchmark : benches[0]);
}
```

```js
if (v && bench) W.writeURL(sel, bench);
```

```js
if (v) {
  const vs = html`<select>${v.variants.map((x) => html`<option selected=${x === sel.variant}>${x}</option>`)}</select>`;
  const gs = html`<select><option value="">all ${v.groups.length} settings</option>${v.groups.map((g) => html`<option value=${g.key} selected=${g.key === sel.group}>${g.label || "the only one"}</option>`)}</select>`;
  vs.onchange = () => setSel({ ...sel, variant: vs.value });
  gs.onchange = () => setSel({ ...sel, group: gs.value || null });
  display(html`<div class="ov-controls"><span>Variant ${vs} <span class="ov-muted">vs ${v.baseLabel}</span></span>${v.groups.length > 1 ? html`<span>Setting ${gs}</span>` : ""}<a href=${"./index.html" + W.query(sel)} style="margin-left:auto; font-size:.85rem;">← Overview</a></div>`);
  if (benches.length > 1) display(W.browser(W.benchRows(inv, benches, cs, objectives), objectives, suiteOf, bench, setBench, (b) => notes(b, cs.flatMap((c) => [c.baseline, c.variant]))));
}
```

```js
const metric = Mutable(objectives[0]);
const setMetric = (k) => (metric.value = k);
```

```js
if (v && bench) {
  const setting = sel.group == null ? (v.groups.length > 1 ? `all ${v.groups.length} settings` : "") : v.groups.find((g) => g.key === sel.group)?.label ?? "";
  const p = W.profile(inv, bench, cs, objectives, { width, metric, onMetric: setMetric, whole });
  display(html`<div class="card ov-card" style="margin-top:1rem;">
    <div class="wl-head"><span class="ov-title">${bench}</span>${O.bang(notes(bench, cs.flatMap((c) => [c.baseline, c.variant])))}<span class="ov-light">${suiteOf(bench)}</span>
      <span class="ov-sub">${sel.variant} <span class="ov-vs">vs</span> ${v.baseLabel}${setting ? ` · ${setting}` : ""}</span>${p.toggle}</div>
    ${p.node}
  </div>`);
}
```

<h2 class="ov-h">Measurements across configurations</h2>

```js
if (v && bench) {
  const ms = html`<select>${metricsShown.map((k) => html`<option value=${k} selected=${k === metric}>${W.label(k)}</option>`)}</select>`;
  ms.onchange = () => setMetric(ms.value);
  display(html`<div class="card ov-card">
    <div class="ov-controls" style="margin-top:0;"><label>Metric ${ms}</label></div>
    ${W.across(experiment, inv, bench, v, sel, metric, { width: width - 40, onSetting: (g) => setSel({ ...sel, group: g }) })}
  </div>`);
}
```

<details>
<summary><strong>Any two configurations</strong></summary>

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

<details class="ov-method">
<summary>Methodology</summary>

- **Change:** per setting, the ratio of medians over invocations, variant over baseline; for percentage metrics (GC overhead, promoted), the difference of medians in percentage points. Over several settings, the geometric mean of the per-setting ratios (mean of differences); the *setting range* is the smallest to largest per-setting change. Invocations are never pooled across settings.
- **Invocation range:** min(variant)/max(baseline) to max(variant)/min(baseline), within one setting.
- **Classes and colours:** as on the Overview: better or worse when the change is at least 3% and the range excludes no change. Only the metrics declared in `experiment.yml` are coloured green or red; the others are diagnostic.
- **Validity:** a tool can flag an invocation as unreliable (olly when runtime events were lost, perf when it missed threads); all of that tool's values for the invocation are excluded, and a red **!** gives the reason. Otherwise times and sizes must be positive, counts and percentages non-negative. Excluded values are drawn as red ×. With a zero baseline the change is shown as *0 → x*.
- **Derived:** IPC is instructions / cycles and CPU cores used is CPU time / wall time, both within one invocation; not computed when an input is excluded.
- **Axis:** multiplicative, bounded at ×4 unless *full range*; bars beyond it end in an arrow. Heatmap colours are by log ratio and saturate at the 90th percentile of the changes, at most ×2; bold cells are beyond the scale.

</details>
