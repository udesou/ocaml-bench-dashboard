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
```

```js
const cell = B.index(measurements);
const benches = B.benchmarksOf(measurements);
const configs = manifest.configs ?? [];
const m = O.model(experiment, cell, benches);
const suites = new Map((manifest.benchmarks ?? []).map((b) => [b.name, b.suite]));
const suiteOf = (b) => suites.get(b) ?? "";
```

<style>
.ov-header h1 { margin: 0 0 .2rem; }
.ov-question { font-size: 1.1rem; margin: 0 0 .6rem; max-width: none; color: var(--theme-foreground-muted); }
.ov-chips { display: flex; flex-wrap: wrap; gap: .35rem; margin-bottom: .7rem; }
.ov-chip { font-size: .8rem; padding: .1rem .55rem; border-radius: 999px; background: var(--theme-background-alt); border: 1px solid var(--theme-foreground-faintest); }
.ov-vary { display: grid; grid-template-columns: repeat(auto-fit, minmax(200px, 1fr)); gap: .6rem; }
.ov-tile { padding: .45rem .7rem; border-radius: 8px; background: var(--theme-background-alt); border: 1px solid var(--theme-foreground-faintest); font-size: .9rem; }
.ov-k { font-size: .78rem; color: var(--theme-foreground-muted); }
.ov-fixed { font-size: .8rem; color: var(--theme-foreground-muted); margin-top: .4rem; }
h2.ov-h { margin: 1.6rem 0 .4rem; font-size: 1.2rem; }
.ov-controls { display: flex; flex-wrap: wrap; gap: .4rem 1.2rem; align-items: center; font-size: .9rem; margin: .3rem 0 .6rem; }
.ov-controls select { max-width: 32rem; }
.ov-sel { margin: 0; padding: .9rem 1.1rem; }
.ov-cmp { display: grid; grid-template-columns: 1fr auto 1fr; gap: .8rem; align-items: start; }
.ov-name { font-weight: 600; font-size: 1.05rem; }
.ov-arrow { align-self: center; font-size: 1.4rem; color: var(--theme-foreground-muted); }
.ov-val { display: inline-block; margin-right: .8rem; font-size: .9rem; }
.ov-diff b { background: color-mix(in srgb, var(--theme-foreground-focus) 18%, transparent); padding: 0 .25rem; border-radius: 4px; }
.ov-cfg { font-family: var(--monospace); font-size: .75rem; color: var(--theme-foreground-muted); margin-top: .25rem; }
.ov-space { margin-top: .5rem; font-size: .9rem; }
.ov-metrics { display: grid; grid-template-columns: 1fr 1fr; gap: 1.5rem; margin: .9rem 0 .2rem; padding-top: .8rem; border-top: 1px solid var(--theme-foreground-faintest); }
.ov-big { font-size: 2.4rem; font-weight: 600; line-height: 1.1; margin: .1rem 0 .2rem; font-family: var(--sans-serif); }
.ov-dist { display: flex; height: 8px; border-radius: 4px; overflow: hidden; margin: .4rem 0 .3rem; background: var(--theme-foreground-faintest); }
.ov-dist span { display: block; height: 100%; }
.ov-counts { font-size: .85rem; }
.ov-excl { margin-top: .6rem; font-size: .8rem; color: var(--theme-foreground-muted); }
.ov-card { margin: 0; padding: .6rem .8rem; }
.ov-card-t { font-weight: 600; font-size: .95rem; margin-bottom: .3rem; }
.ov-note { font-size: .82rem; color: var(--theme-foreground-muted); margin-top: .3rem; }
.ov-heat { display: grid; grid-template-columns: repeat(2, max-content); gap: .2rem 1rem; }
.ov-heat-t { font-size: .82rem; font-weight: 600; }
.ov-pick { font-size: .9rem; margin: 0 0 .4rem; }
.ov-list { width: 100%; font-size: .85rem; border-collapse: collapse; }
.ov-list th { font-weight: normal; color: var(--theme-foreground-muted); text-align: right; font-size: .75rem; }
.ov-list td { padding: .12rem .3rem; text-align: right; white-space: nowrap; }
.ov-list td.ov-bench { text-align: left; white-space: normal; }
.ov-list tbody tr:hover { background: color-mix(in srgb, var(--theme-foreground-focus) 10%, transparent); cursor: default; }
.ov-suite { display: block; font-size: .72rem; color: var(--theme-foreground-muted); }
.ov-conc { font-size: .8rem; margin-top: .4rem; padding: .2rem .5rem; border-radius: 6px; background: color-mix(in srgb, #d08a00 15%, transparent); }
.ov-best { width: 100%; font-size: .88rem; border-collapse: collapse; }
.ov-best th { text-align: left; font-weight: 600; padding: .2rem .4rem; }
.ov-best td { padding: .3rem .4rem; border-top: 1px solid var(--theme-foreground-faintest); vertical-align: top; }
.ov-muted { color: var(--theme-foreground-muted); }
.ov-better { color: #0ca30c; }
.ov-worse { color: #d03b3b; }
.ov-toggle { margin-left: auto; font-weight: normal; font-size: .82rem; }
.ov-title { font-size: 1.15rem; font-weight: 600; }
.ov-sub { font-size: .88rem; margin: .2rem 0 .5rem; }
.ov-split { font-size: .78rem; color: var(--theme-foreground-muted); margin-top: .15rem; }
.ov-tag { font-size: .7rem; padding: 0 .35rem; border-radius: 4px; border: 1px solid var(--theme-foreground-faint); color: var(--theme-foreground-muted); }

.ov-controls { display: flex; flex-wrap: wrap; gap: .5rem 1.4rem; align-items: center; font-size: .9rem; margin: .5rem 0 .8rem; }
.ov-controls select, .ov-controls input { min-height: 28px; padding: 2px 6px; font-size: .88rem; }
.ov-controls label { display: inline-flex; align-items: center; gap: .4rem; }
.ov-sel { padding: 1.1rem 1.3rem; }
.ov-title { font-size: 1.3rem; font-weight: 650; }
.ov-vs { color: var(--theme-foreground-muted); font-weight: 400; }
.ov-sub { font-size: .92rem; margin: .25rem 0 .2rem; color: var(--theme-foreground-alt); }
.ov-metrics { gap: 2.5rem; margin-top: 1rem; padding-top: 1rem; }
.ov-mk { font-size: .85rem; font-weight: 600; color: var(--theme-foreground-alt); text-transform: uppercase; letter-spacing: .03em; }
.ov-big { font-size: 2.6rem; margin: .15rem 0 .35rem; }
.ov-dist { height: 10px; border-radius: 5px; margin: .2rem 0 .45rem; }
.ov-counts { font-size: .95rem; }
.ov-top3 { font-size: .88rem; margin-top: .3rem; color: var(--theme-foreground-alt); cursor: help; }
.ov-info { color: var(--theme-foreground-muted); }
.ov-foot { font-size: .85rem; color: var(--theme-foreground-alt); margin-top: .7rem; }
.ov-light { font-weight: 400; color: var(--theme-foreground-muted); font-size: .88rem; }
.ov-cellsub { font-size: .8rem; color: var(--theme-foreground-alt); font-weight: 400; }
.ov-best, .ov-list { width: 100%; max-width: none; }
.ov-best { table-layout: fixed; }
.ov-hover { text-decoration: underline dotted; text-underline-offset: 3px; }
.ov-colh { display: inline-block; white-space: normal; max-width: 6.5rem; line-height: 1.15; }
.ov-best th:first-child { width: 9rem; }
.ov-best th, .ov-best td { padding: .4rem .5rem; text-align: left; }
.ov-heat { justify-content: center; }
.ov-card > .ov-legend, .ov-legend { display: flex; flex-direction: column; align-items: center; font-size: .78rem; color: var(--theme-foreground-alt); margin-top: .2rem; }
.ov-key { display: inline-flex; gap: .9rem; font-size: .8rem; font-weight: 400; color: var(--theme-foreground-alt); }
.ov-key span { display: inline-flex; align-items: center; gap: .3rem; }
.ov-dot { display: inline-block; width: 9px; height: 9px; border-radius: 50%; background: #d03b3b; }
.ov-hollow { background: none; border: 1.5px solid #d03b3b; }
.ov-sq { display: inline-block; width: 10px; height: 10px; background: var(--theme-foreground-faintest); }
.ov-card { overflow-x: auto; }
.ov-list { table-layout: auto; }
.ov-list td.ov-bench { word-break: break-word; min-width: 9rem; }
.ov-list td { padding: .15rem .35rem; }
.ov-tag { white-space: normal; display: inline-block; line-height: 1.2; }
.ov-list td:last-child { white-space: normal; }
.ov-partial { color: #d03b3b; font-weight: 700; margin-left: .35rem; cursor: help; }
.ov-pager { display: flex; align-items: center; justify-content: flex-end; gap: .5rem; margin-top: .4rem; font-size: .8rem; color: var(--theme-foreground-muted); }
.ov-pager button { min-width: 1.8rem; height: 1.6rem; border: 1px solid var(--theme-foreground-faintest); border-radius: 4px; background: none; color: inherit; cursor: pointer; }
.ov-pager button:disabled { opacity: .35; cursor: default; }
.ov-method { margin-top: 1.5rem; font-size: .9rem; }
.ov-method li { max-width: none; margin: .25rem 0; }
</style>

```js
display(O.header(experiment, manifest, benches));
```

<h2 class="ov-h">Comparison</h2>

```js
const vi = view(Inputs.radio(m.map((_, i) => i), { format: (i) => m[i].title, value: 0, label: "Compare by" }));
```

```js
const sel = Mutable(null);
const setSel = (s) => (sel.value = s);
const pick = (c) => setSel({ vi: c.vi, variant: c.variantLabel, group: c.groupKey });
```

```js
setSel(O.defaultSelection(m, vi));
```

```js
if (sel && sel.vi === vi) {
  const v = m[vi];
  const vs = html`<select>${v.variants.map((x) => html`<option selected=${x === sel.variant}>${x}</option>`)}</select>`;
  const gs = html`<select><option value="">all ${v.groups.length} settings</option>${v.groups.map((g) => html`<option value=${g.key} selected=${g.key === sel.group}>${g.label || "the only one"}</option>`)}</select>`;
  vs.onchange = () => setSel({ ...sel, variant: vs.value });
  gs.onchange = () => setSel({ ...sel, group: gs.value || null });
  display(html`<div class="ov-controls"><span>Variant ${vs} <span class="ov-muted">vs ${v.baseLabel}</span></span>${v.groups.length > 1 ? html`<span>Setting ${gs}</span>` : ""}</div>`);
  display(O.selectionCard(experiment, m, sel, manifest));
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
if (sel && sel.vi === vi) display(O.workloads(experiment, m, sel, suiteOf, { width }));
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
