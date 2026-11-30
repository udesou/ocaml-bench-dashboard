---
toc: false
---

```js
const measurements = await FileAttachment("data/measurements.json").json();
const manifest = await FileAttachment("data/manifest.json").json();
const experiment = await FileAttachment("data/experiment.json").json();
const build = await FileAttachment("data/build.json").json();
const runZip = FileAttachment("data/run.zip");
import * as B from "./components/bench.js";
import * as O from "./components/overview.js";
import * as W from "./components/workload.js";
import * as A from "./components/absolute.js";
import {viewGroups} from "./components/views.js";
```

```js
const inv = W.invocations(measurements);
const benches = B.benchmarksOf(measurements);
const suites = new Map((manifest.benchmarks ?? []).map((b) => [b.name, b.suite]));
const suiteOf = (b) => suites.get(b) ?? "";
const metrics = B.shownMetrics(measurements);
const whole = B.wholeMetric(measurements);
const choices = A.columnChoices(experiment);
const dimLabel = (n) => { const d = experiment.dimensions.find((x) => x.name === n); return d?.label ?? n; };
```

<link rel="stylesheet" href="./ov.css">

# Absolute values

<div class="ov-question">${experiment.title ?? manifest.run_id}</div>

```js
if (whole.size) display(html`<div>${O.wholeNote(whole)}</div>`);
```

```js
// State, kept in the URL: metric, columns, pinned dimensions, filter, sort.
const p = new URLSearchParams(location.search);
const state = {
  metric: metrics.includes(p.get("metric")) ? p.get("metric") : (experiment.metrics ?? []).find((k) => metrics.includes(k)) ?? metrics[0],
  cols: choices.includes(p.get("cols")) ? p.get("cols") : A.defaultColumns(experiment),
  pins: (() => { try { return JSON.parse(p.get("pin") ?? "{}"); } catch { return {}; } })(),
  q: p.get("q") ?? "",
  sort: { col: 0, dir: -1 },
};
const fixPins = () => {
  const out = {};
  for (const { d, vs, def } of A.pinChoices(experiment, state.cols))
    out[d.name] = vs.some((v) => JSON.stringify(v ?? null) === JSON.stringify(state.pins[d.name] ?? null)) && d.name in state.pins ? state.pins[d.name] : def;
  state.pins = out;
};
fixPins();

// The Comparisons page for a benchmark, at a configuration when one is given.
function comparisonsLink(bench, cfg) {
  const q = new URLSearchParams({ bench, metric: state.metric });
  const order = [...experiment.compare.keys()].sort((a, b) => (experiment.compare[b].over.includes(state.cols) ? 1 : 0) - (experiment.compare[a].over.includes(state.cols) ? 1 : 0));
  q.set("view", order[0] ?? 0);
  if (cfg)
    for (const vi of order) {
      const g = viewGroups(experiment, experiment.compare[vi]).find((g) => g.baseline === cfg || g.variants.some((x) => x.id === cfg));
      if (!g || !g.variants.length) continue;
      q.set("view", vi);
      q.set("variant", (g.variants.find((x) => x.id === cfg) ?? g.variants[0]).label);
      q.set("setting", g.key);
      break;
    }
  return "./comparisons.html?" + q;
}

let rows = [], cols = [];
const box = html`<div></div>`;
const controls = html`<div class="ov-controls" style="margin-top:0; flex-wrap:wrap;"></div>`;
const search = html`<input type="search" placeholder="filter benchmarks" style="width:14rem;" value=${state.q}>`;
const count = html`<span class="ov-muted"></span>`;
search.oninput = () => { state.q = search.value; draw(); };

function drawControls() {
  const ms = html`<select>${W.GROUPS.map(([g, ks]) => html`<optgroup label=${g}>${ks.filter((k) => metrics.includes(k)).map((k) => html`<option value=${k} selected=${k === state.metric}>${W.label(k)}</option>`)}</optgroup>`)}</select>`;
  ms.onchange = () => { state.metric = ms.value; draw(); };
  const cs = html`<select>${choices.map((c) => html`<option value=${c} selected=${c === state.cols}>${c === A.ALL ? "all configurations" : dimLabel(c)}</option>`)}</select>`;
  cs.onchange = () => { state.cols = cs.value; fixPins(); drawControls(); draw(); };
  const pins = A.pinChoices(experiment, state.cols).map(({ d, vs }) => {
    const s = html`<select>${vs.map((v, i) => html`<option value=${i} selected=${JSON.stringify(v ?? null) === JSON.stringify(state.pins[d.name] ?? null)}>${v === undefined ? "n/a" : d.kind === "boolean" ? (v ? "on" : "off") : String(v)}</option>`)}</select>`;
    s.onchange = () => { state.pins = { ...state.pins, [d.name]: vs[+s.value] }; draw(); };
    return html`<label>${d.label ?? d.name} ${s}</label>`;
  });
  controls.replaceChildren(html`<label>Metric ${ms}</label>`, html`<label>Columns ${cs}</label>`, ...pins, html`<span>${search} ${count}</span>`);
}

function draw() {
  cols = A.columns(experiment, state.cols, state.pins);
  const q = state.q.toLowerCase();
  const all = benches
    .map((b) => ({ benchmark: b, suite: suiteOf(b), cells: cols.map((c) => A.cell(inv, b, c.cfg, state.metric)) }))
    .filter((r) => r.cells.some((c) => c.status !== "not_measured"));
  rows = all.filter((r) => !q || r.benchmark.toLowerCase().includes(q) || r.suite.toLowerCase().includes(q));
  count.textContent = rows.length === all.length ? `${all.length} benchmark${all.length === 1 ? "" : "s"}` : `${rows.length} of ${all.length} benchmarks`;
  if (state.sort.col !== "bench" && state.sort.col >= cols.length) state.sort = { col: 0, dir: -1 };
  const shown = A.sortRows(rows, state.sort);
  box.replaceChildren(A.table(shown, cols, state.metric, {
    sort: state.sort,
    onSort: (col) => { state.sort = { col, dir: state.sort.col === col ? -state.sort.dir : col === "bench" ? 1 : -1 }; draw(); },
    onBench: (b) => (location.href = comparisonsLink(b)),
    onCell: (b, cfg) => (location.href = comparisonsLink(b, cfg)),
  }));
  const u = new URLSearchParams({ metric: state.metric, cols: state.cols });
  if (Object.keys(state.pins).length) u.set("pin", JSON.stringify(state.pins));
  if (state.q) u.set("q", state.q);
  history.replaceState(null, "", "?" + u + location.hash);
}

drawControls();
draw();
display(html`<div class="card ov-card">${controls}${box}
  <div class="ov-foot">Median of valid invocations; hover a cell for the invocation range. <span class="ab-bang">!</span> invocations excluded, – not measured. Click a benchmark to open it in Comparisons.</div>
</div>`);
```

<h2 class="ov-h">Data</h2>

```js
const csvLink = html`<a class="ab-dl" href="#">CSV</a>`;
csvLink.onclick = (e) => {
  e.preventDefault();
  const blob = new Blob([A.csv(experiment, A.sortRows(rows, state.sort), cols, state.metric)], { type: "text/csv" });
  const a = html`<a href=${URL.createObjectURL(blob)} download=${`${manifest.run_id}-${state.metric}.csv`}></a>`;
  a.click();
  URL.revokeObjectURL(a.href);
};
display(html`<div class="card ov-card">
  <table class="ab-data">
    <tr><td><b>Run data</b></td><td>Contract artifacts and <code>experiment.yml</code>, unchanged, including invalid measurements.</td><td><a class="ab-dl" href=${await runZip.url()} download=${`${manifest.run_id}.zip`}>ZIP</a></td></tr>
    <tr><td><b>Current table</b></td><td>The medians above, with configuration dimensions and invocation counts.</td><td>${csvLink}</td></tr>
  </table>
  <div class="ov-foot">Dashboard ${build.commit}${build.dirty ? " (modified)" : ""} · contract ${build.schema_version}</div>
</div>`);
```
