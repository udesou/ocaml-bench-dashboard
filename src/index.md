---
toc: false
---

```js
const measurements = await FileAttachment("data/measurements.json").json();
const build = await FileAttachment("data/build.json").json();
const manifest = await FileAttachment("data/manifest.json").json();
const experiment = await FileAttachment("data/experiment.json").json();
import * as B from "./components/bench.js";
import * as O from "./components/overview.js";
import * as V from "./components/views.js";
import * as W from "./components/workload.js";
```

```js
const cell = B.index(measurements);
const benches = B.benchmarksOf(measurements);
const configs = manifest.configs ?? [];
const m = O.model(experiment, cell, benches);
const suites = new Map((manifest.benchmarks ?? []).map((b) => [b.name, b.suite]));
const suiteOf = (b) => suites.get(b) ?? "";
const whole = B.wholeMetric(measurements);
const fl = B.flagged(measurements, whole);
const notes = (b, cfgs) => B.flagNotes(fl, b, cfgs);
```

<link rel="stylesheet" href="./ov.css">

```js
display(O.header(experiment, manifest, benches, whole));
```

<h2 class="ov-h">Comparison</h2>

```js
const fromURL = W.readURL(m);
const vi = view(Inputs.radio(m.map((_, i) => i), { format: (i) => m[i].title, value: fromURL.vi, label: "Compare by" }));
```

```js
const sel = Mutable(null);
const setSel = (s) => (sel.value = s);
const pick = (c) => setSel({ vi: c.vi, variant: c.variantLabel, group: c.groupKey });
```

```js
{
  const d = O.defaultSelection(m, vi);
  setSel(vi === fromURL.vi && fromURL.variant ? { vi, variant: fromURL.variant, group: fromURL.group ?? (m[vi].groups.length === 1 ? m[vi].groups[0].key : null) } : d);
}
```

```js
if (sel) W.writeURL(sel);
```

```js
if (sel && sel.vi === vi) {
  const v = m[vi];
  const vs = html`<select>${v.variants.map((x) => html`<option selected=${x === sel.variant}>${x}</option>`)}</select>`;
  const gs = html`<select><option value="">all ${v.groups.length} settings</option>${v.groups.map((g) => html`<option value=${g.key} selected=${g.key === sel.group}>${g.label || "the only one"}</option>`)}</select>`;
  vs.onchange = () => setSel({ ...sel, variant: vs.value });
  gs.onchange = () => setSel({ ...sel, group: gs.value || null });
  display(html`<div class="ov-controls"><span>Variant ${vs} <span class="ov-muted">vs ${v.baseLabel}</span></span>${v.groups.length > 1 ? html`<span>Setting ${gs}</span>` : ""}</div>`);
  display(O.selectionCard(experiment, m, sel, manifest, notes));
}
```

<h2 class="ov-h">Overall effects</h2>

```js
if (sel && sel.vi === vi) display(O.viewPanels(experiment, m, sel, pick, { width }));
```

```js
const best = sel && sel.vi === vi ? O.bestSettings(experiment, m, sel, cell, benches) : "";
if (best) display(html`<div style="margin-top:1rem;">${best}</div>`);
```

```js
if (sel && sel.vi === vi) display(O.workloads(experiment, m, sel, suiteOf, { width, notes,
  open: ({ bench, group }) => (location.href = "./comparisons.html" + W.query(group != null ? { ...sel, group } : sel, bench ?? (benches.length === 1 ? benches[0] : null))) }));
```

<details class="ov-method">
<summary>Methodology</summary>

- **Per benchmark:** the ratio of medians over invocations, variant over baseline. The invocation range is min(variant)/max(baseline) to max(variant)/min(baseline): within-run variability, not a confidence interval. Non-positive values are invalid measurements and are excluded.
- **Classes:** *better* or *worse* when the change is at least 3% and the invocation range excludes 1.0. Otherwise neutral: *small* (range excludes 1.0, under 3%), *variable* (at least 3%, range includes 1.0) or *within threshold*.
- **Across matched settings:** a benchmark's change is the geometric mean over the settings it was measured in, each setting weighted equally; a red **!** marks a benchmark not measured in every setting. It is better or worse when that change is at least 3% and it is better (worse) in most settings; otherwise *mixed* (some settings clear), *variable* (none clear), *small* or *within threshold*.
- **Headline:** the geometric mean over benchmarks, each weighted equally whatever its coverage. *Excluding top 3 contributors* recomputes it without the three largest changes.
- **Few benchmarks** (under 5): counts are over settings rather than benchmarks.
- **Best observed settings:** within the selected comparison, each side's fastest and lowest-RSS settings against its own default (the declared default of each dimension). For a comparison between sides (e.g. runtimes), *Direct comparison* is the variant against the baseline at the defaults and at each side's optimum. Shown when there are at least 3 settings.
- **Space × time:** a change within ±3% on one axis counts as none, so the bands along the axes take the other metric's colour. The default axes stop at 2.5 times the 90th percentile; points beyond are drawn on the edge (▲).

</details>

<details>
<summary>Machine and run</summary>

```js
const mach = manifest.machine ?? {};
// Every machine field the contract carries, in a sensible order; only the ones
// actually recorded for this run are shown (legacy runs may only have a host).
const machineFields = [
  ["Host", mach.hostname],
  ["CPU", mach.cpu_model],
  ["Cores", mach.cores],
  ["Kernel", mach.kernel],
  ["Governor", mach.governor],
  ["isolcpus", mach.isolcpus],
  ["Turbo", mach.turbo == null ? null : mach.turbo ? "on" : "off"],
].filter(([, v]) => v != null && v !== "");
// What the benchmark binaries were built from (manifest.builds): per source repo,
// its commit(s) with a count of programs, and how many carried uncommitted
// changes; builds outside git are identified only by a hash of their files.
function groupBy(xs, key) {
  const m = new Map();
  for (const x of xs) {
    const k = key(x);
    if (!m.has(k)) m.set(k, []);
    m.get(k).push(x);
  }
  return m;
}
const plural = (n, w) => `${n} ${w}${n === 1 ? "" : "s"}`;
function buildsSummary(builds) {
  const programs = (bs) => new Set(bs.map((b) => `${b.benchmark.suite}/${b.benchmark.name}`)).size;
  const bySource = groupBy(builds, (b) => b.source ?? null);
  return [...bySource].map(([source, bs]) => {
    if (source == null) return `local (not in git): ${plural(programs(bs), "program")}, by content hash`;
    const name = source.replace(/\.git$/, "").split("/").pop();
    const commits = [...groupBy(bs, (b) => b.commit)];
    const at = commits.length === 1
      ? `@ ${commits[0][0].slice(0, 7)}`
      : commits.map(([c, cb]) => `@ ${c.slice(0, 7)} (${programs(cb)})`).join(", ");
    const dirty = programs(bs.filter((b) => b.dirty));
    return `${name} ${at}` + (dirty ? ` ⚠ ${plural(dirty, "program")} built with uncommitted changes` : "");
  }).join(" · ") || null;
}
const benchmarksBuilt = buildsSummary(manifest.builds ?? []);
const runMeta = [
  ["Run", manifest.run_id],
  ["Created", manifest.created_at],
  ["Produced by", manifest._produced_by],
  ["Dashboard", `${build.commit}${build.dirty ? " (modified)" : ""} · contract ${build.schema_version}`],
  ["Tools", Object.entries(manifest.tool_versions ?? {}).map(([t, v]) => `${t} ${v}`).join(" · ") || null],
].filter(([, v]) => v != null && v !== "");
const kv = (pairs) => html`<dl style="display:grid; grid-template-columns:auto 1fr; gap:.15rem 1rem; margin:.4rem 0 0;">
  ${pairs.map(([k, v]) => html`<dt style="color:var(--theme-foreground-muted); white-space:nowrap;">${k}</dt><dd style="margin:0; word-break:break-word;">${v}</dd>`)}
</dl>`;
const runCards = html`<div class="grid grid-cols-2" style="gap:1rem;">
  <div class="card"><h2 style="margin:0 0 .1rem;">Machine</h2>${kv(machineFields)}</div>
  <div class="card"><h2 style="margin:0 0 .1rem;">Run</h2>${kv(runMeta)}
    <dl style="display:grid; grid-template-columns:auto 1fr; gap:.15rem 1rem; margin:.15rem 0 0;">
      <dt style="color:var(--theme-foreground-muted); white-space:nowrap;">Runtimes</dt>
      <dd style="margin:0;">${[...new Set(configs.map((c) => B.runtimeId(c)))].join(" · ")}</dd>
    </dl>
    ${benchmarksBuilt ? html`<div style="margin:.15rem 0 0;"><div style="color:var(--theme-foreground-muted);">Benchmarks</div><div>${benchmarksBuilt}</div></div>` : ""}
  </div>
</div>`;
```

```js
display(runCards);
```

</details>
