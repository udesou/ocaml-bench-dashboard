// node --test test/  (npm test)
import test from "node:test";
import assert from "node:assert/strict";
import {invocations, values, stat, profileRow, fmtPct, heatBound, flagged, flagNotes, wholeMetric, heatText, inkOn} from "../src/components/stats.js";

const OLLY_BAD = "olly: stats_reliable is false (runtime events lost)";
const metric = (name, value, source, invalid) => ({ name, value, unit: "", source, layer: 1, ...(invalid ? { invalid } : {}) });
// one record per invocation: wall/cpu from olly, instructions/cycles from perf
const rec = (cfg, i, { wall, instr, cycles = 1e9, ollyBad, extra = [] }) => ({
  benchmark: { name: "b", suite: "s" }, config: { config_id: cfg }, invocation: i,
  metrics: [metric("wall_time", wall, "olly", ollyBad), metric("cpu_time", wall, "olly", ollyBad),
    metric("instructions", instr, "perf"), metric("cycles", cycles, "perf"), ...extra],
});
const cmp = (baseline, variant, group = null) => ({ baseline, variant, group, groupKey: group, variantLabel: "v" });

test("an unreliable olly invocation drops its olly values but keeps its perf values", () => {
  const inv = invocations([
    rec("A", 0, { wall: 10, instr: 100 }), rec("A", 1, { wall: 10, instr: 100 }),
    rec("B", 0, { wall: 20, instr: 200 }), rec("B", 1, { wall: -5e6, instr: 200, ollyBad: OLLY_BAD }),
  ]);
  const w = values(inv, "b", "B", "wall_time");
  assert.deepEqual(w.map((p) => p.valid), [true, false]);
  assert.equal(w[1].why, OLLY_BAD);
  assert.equal(stat(inv, "b", "A", "B", "wall_time").ratio, 2);
  assert.equal(stat(inv, "b", "A", "B", "instructions").ratio, 2);
  assert.equal(values(inv, "b", "B", "instructions").filter((p) => p.valid).length, 2);
});

test("a flagged input makes the derived metric of that invocation invalid", () => {
  const PERF_BAD = "perf: task-clock well below CPU time (threads missed)";
  const r = rec("A", 0, { wall: 10, instr: 100 });
  r.metrics = r.metrics.map((m) => (m.source === "perf" ? { ...m, invalid: PERF_BAD } : m));
  const ipc = values(invocations([r]), "b", "A", "ipc");
  assert.equal(ipc[0].valid, false);
  assert.equal(ipc[0].why, PERF_BAD);
  assert.equal(values(invocations([r]), "b", "A", "cores")[0].valid, true);
});

test("flagNotes counts excluded invocations per reason, over the given configs", () => {
  const ms = [rec("A", 0, { wall: 1, instr: 1, ollyBad: OLLY_BAD }), rec("B", 0, { wall: 1, instr: 1, ollyBad: OLLY_BAD })];
  assert.deepEqual(flagNotes(flagged(ms), "b", ["A"]), [`1 invocation excluded (${OLLY_BAD})`]);
  assert.deepEqual(flagNotes(flagged(ms), "b", ["A", "B"]), [`2 invocations excluded (${OLLY_BAD})`]);
});

test("across settings: geomean over the settings measured, with coverage", () => {
  const inv = invocations([
    rec("A1", 0, { wall: 10, instr: 1 }), rec("B1", 0, { wall: 20, instr: 1 }),
    rec("A2", 0, { wall: 10, instr: 1 }), rec("B2", 0, { wall: 5, instr: 1 }),
    rec("A3", 0, { wall: 10, instr: 1 }), rec("B3", 0, { wall: -1, instr: 1, ollyBad: OLLY_BAD }),
  ]);
  const row = profileRow(inv, "b", [cmp("A1", "B1", "1"), cmp("A2", "B2", "2"), cmp("A3", "B3", "3")], "wall_time");
  assert.equal(row.settings, 2);
  assert.equal(row.total, 3);
  assert.ok(Math.abs(row.ratio - 1) < 1e-12); // geomean(2, 0.5)
  assert.equal(row.lo, 0.5);
  assert.equal(row.hi, 2);
  assert.deepEqual(row.flags, [`1 value excluded (${OLLY_BAD})`]);
});

test("a zero baseline gives no ratio but keeps the absolute values", () => {
  const extra = (n) => [metric("major_collections", n, "olly")];
  const inv = invocations([rec("A", 0, { wall: 1, instr: 1, extra: extra(0) }), rec("B", 0, { wall: 1, instr: 1, extra: extra(3) })]);
  const s = stat(inv, "b", "A", "B", "major_collections");
  assert.equal(s.ratio, null);
  assert.equal(s.mb, 0);
  assert.equal(s.mv, 3);
  const z = invocations([rec("A", 0, { wall: 1, instr: 1, extra: extra(0) }), rec("B", 0, { wall: 1, instr: 1, extra: extra(0) })]);
  assert.equal(stat(z, "b", "A", "B", "major_collections").ratio, 1);
});

test("non-positive times are invalid; zero counts are valid", () => {
  const inv = invocations([rec("A", 0, { wall: 0, instr: 0 })]);
  assert.equal(values(inv, "b", "A", "wall_time")[0].valid, false);
  assert.equal(values(inv, "b", "A", "instructions")[0].valid, true);
});

test("extreme ratios keep their value and read as multipliers", () => {
  assert.equal(fmtPct(33.2), "×33");
  assert.equal(fmtPct(1 / 128), "÷128");
  assert.equal(fmtPct(1.5), "+50.0%");
  assert.equal(fmtPct(0.97), "−3.0%");
});

test("heatmap colours saturate at most at x2, and report what is beyond", () => {
  const b = heatBound([-26, -26, -27, +3198, +3196, +2486, +964, +2689]);
  assert.ok(Math.abs(b.back(b.m) - 100) < 1e-9);
  assert.ok(b.saturated(3198) && !b.saturated(-26) && b.anySaturated);
  const small = heatBound([-3.7, -4.7, -6.2, 12, 8.5]);
  assert.ok(small.back(small.m) >= 8.5 && small.back(small.m) <= 12.0001);
  assert.ok(!small.saturated(-6.2));
});

test("a metric with no valid value in the run is reported once, not per benchmark", () => {
  const BUG = "OCaml 5.5.0 reports minor allocation in bytes";
  const ms = [rec("A", 0, { wall: 1, instr: 1, ollyBad: OLLY_BAD }), rec("A", 1, { wall: 1, instr: 1 }), rec("A", 2, { wall: 1, instr: 1 })];
  ms[0].metrics.push(metric("minor_words", 8, "olly", OLLY_BAD));
  ms[1].metrics.push(metric("minor_words", 8, "olly", BUG));
  ms[2].metrics.push(metric("minor_words", 8, "olly", BUG));
  const whole = wholeMetric(ms);
  assert.deepEqual([...whole.keys()], [BUG]); // the reason for most of its values
  assert.deepEqual([...whole.get(BUG)], ["minor_words"]);
  assert.deepEqual(flagNotes(flagged(ms, whole), "b", ["A"]), [`1 invocation excluded (${OLLY_BAD})`]);
  ms.push(rec("B", 0, { wall: 1, instr: 1, extra: [metric("minor_words", 1, "olly")] }));
  assert.equal(wholeMetric(ms).size, 0); // valid on another config: flagged per benchmark instead
});

test("heatmap text: x/÷ beyond x10, and ink readable on the cell", () => {
  assert.equal(heatText(15087), "×152");
  assert.equal(heatText(-95), "÷20");
  assert.equal(heatText(-26.4), "-26");
  assert.equal(heatText(2.5, true), "+2.5");
  assert.equal(inkOn("rgb(165, 0, 38)"), "white");
  assert.equal(inkOn("#e4e4e1"), "#222");
});
