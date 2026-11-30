# Experiments

A *run* measures a set of benchmarks under a set of configs. A *config* is a runtime plus the modifiers applied to it, as listed in the run's YAML file (e.g. `ocaml-5.5.1|jemalloc|s-524288`).

## 1. Facts and interpretation

A run produces two kinds of data: facts and an interpretation.

*Facts* record what ran and what was measured, and are fixed per run. They consist of:

- `config`: the runtime (`type`, `version`, `commit`, `configure_args`, `runtime_name`) and the modifiers applied, excluding `measurement_only` ones.
- `config_id`: a hash of the config. Two measurements belong to the same config iff they have the same `config_id`.
- dimensions: named axes, and each config's value on them (section 2).
- `measurement`: one record per (benchmark, `config_id`, invocation, tool).

The *interpretation* says how to analyse the facts. It can change at any time without re-running, but each dashboard is built from one fixed interpretation (changing it generates a different dashboard). It consists of:

- experiment: title, question, primary metrics.
- views: comparisons over dimensions (section 3).

Facts are stored in `contract/manifest.json` and `contract/measurements/*.ndjson`. The interpretation is stored in `experiment.yml`, beside `contract/`. Both are written by the producer from the run's YAML file. `experiment.yml` may be edited afterwards to generate a different dashboard.

Rules:

- The interpretation never changes the facts.
- Views refer to configs only through dimension values.
- A view that selects no configs is reported as a warning and not rendered.
- For older runs, dimensions missing from the manifest are derived from the configs (section 2, fallback), and views missing from `experiment.yml` are inferred.

## 2. Dimensions

A dimension is a named axis along which configs differ, which defines what the experiment is about. Each config has at most one value per dimension.

### Declaration

Dimensions are declared in the `experiment` block of the run's YAML file:

```yaml
experiment:
  dimensions:
    compiler:   {kind: categorical, values: [ocaml, oxcaml]}
    allocator:  {kind: categorical, default: glibc, values: [glibc, glibc_tuned, jemalloc, tcmalloc]}
    fp:         {kind: boolean, default: false}
    minor_heap: {kind: numeric, default: 262144, units: words}
```

Where:

- `kind`: `boolean`, `categorical` or `numeric`.
- `values`: for `categorical` only. The allowed values, in display order.
- `default`: the value of a config that gets none. Without a default, such a config is `n/a` on that dimension and is excluded from views over it.
- `label`, `units`: display only.

### References

Runtimes and modifiers give configs their values:

```yaml
runtimes:
  ocaml-5.5.1-fp:
    ...
    dimensions: {compiler: ocaml, fp: true}

modifiers:
  jemalloc:
    type: EnvVar
    var: LD_PRELOAD
    val: /usr/lib/x86_64-linux-gnu/libjemalloc.so.2
    dimension: allocator
  glibc_tuned:
    type: ModifierSet
    val: "glibc_mmap32m|glibc_trim64m"
    dimension: allocator
  s:
    type: OCamlRunParam
    val: "s={0}"
    dimension: minor_heap
```

- A runtime gives values through `dimensions:`.
- A modifier gives a value to the dimension named by `dimension:`, according to its kind:
  - `categorical`: `value:` if set, otherwise the modifier name.
  - `boolean`: `true`.
  - `numeric`: the token's value (`s-524288` gives 524288), including tokens expanded from `config_sweep`.
- A `ModifierSet` gives its own value. Its members give theirs too, if they have one.

### Rules

Checked by the producer before the run starts. The ingestor checks them again from the manifest, except 4 and 6, which need the run's YAML file.

1. A reference to an undeclared dimension is an error.
2. A categorical value not in `values` is an error.
3. A numeric token that does not parse as a number is an error.
4. A config that gets two values for one dimension is an error.
5. Two configs with the same values on every dimension are an error (i.e., something varies that no dimension names).
6. A declared dimension that nothing references is reported as a warning.
7. A dimension with a single value across all configs is constant. It is shown in the run header, not offered as an axis.

### Resolution

The manifest contains the dimension declarations and each config's values (keyed by `config_id`). Dimensions are not part of `config_id`: they are derived from the config, and rule 5 makes that derivation one-to-one.

### Fallback

For a manifest that declares no dimensions (older runs, or runs without an `experiment` block), dimensions are derived from the configs:

- `runtime`: categorical, one value per `runtime_name`.
- A modifier registered in `dimension_of_modifier` gives its canonical dimension (`s` gives `minor_heap`).
- Any other modifier gives a dimension under its own name: a flag gives boolean `true` (default `false`); a `name-value` token gives its value (numeric if it parses as a number, categorical otherwise).
- `measurement_only` modifiers do not contribute to dimensions.

## 3. Views

A view compares configs along one or more dimensions. Views are listed under `compare` in `experiment.yml`:

```yaml
title: Allocator sweep
question: Which allocator should OCaml and OxCaml use by default?
metrics: [wall_time, max_rss]

compare:
  # Each allocator vs glibc, within each compiler.
  - over: allocator
    baseline: glibc
  # OxCaml vs OCaml, at each allocator.
  - over: compiler
    baseline: ocaml
  # OxCaml vs OCaml, with jemalloc only.
  - over: compiler
    baseline: ocaml
    fix: {allocator: jemalloc}
  # Every (compiler, allocator) pair vs OCaml with glibc.
  - over: [compiler, allocator]
    baseline: {compiler: ocaml, allocator: glibc}
```

Where:

- `over`: the dimension being compared, or a list of dimensions.
- `baseline`: the value of `over` that the others are compared against. For a list, a map with one value per dimension.
- `fix`: values of other dimensions. Only configs with these values are included.
- `title`: optional. Without it, the title is generated from the kinds of the `over` dimensions:
  - one boolean: "Effect of frame pointers";
  - one categorical: "Allocator comparison";
  - one numeric: "Minor heap sweep";
  - several numerics: "Minor heap and space overhead tuning";
  - several booleans: "Frame pointers and flambda configurations".

  `fix` is not part of the generated title, so give a `title` to views that use it.

Every other non-constant dimension is *matched*: configs are grouped by their values on the matched dimensions, and each config is compared only with the baseline config of its own group. In the first view above, `compiler` is matched, so jemalloc on OxCaml is compared with glibc on OxCaml, never with glibc on OCaml.

For each benchmark and metric, a view reports the ratio of each config to the baseline config of its group.

### Rules

1. Each dimension in `over` must be declared and non-constant.
2. The `baseline` must give a value for every dimension in `over`, and some config must have those values.
3. `fix` must not include a dimension in `over`, and some config must have its values.
4. A group without a baseline config is reported as a warning and skipped.
5. Configs that are `n/a` on `over` or on a matched dimension are excluded.
6. A view that selects no configs is reported as a warning and not rendered.

### Default views

Without `compare` (including older runs), one view is inferred per non-constant dimension, with `baseline` set to:

- the dimension's `default`, if declared;
- otherwise `false` for booleans, the first of `values` for categoricals, and the smallest value for numerics.

The `comparisons` field of older manifests is deprecated.

## 4. Example: allocators

The question: which `malloc` should OCaml and OxCaml use? Every benchmark runs on OCaml 5.5.1 and OxCaml under glibc (unmodified), glibc with tuned thresholds, jemalloc, tcmalloc and mimalloc.

### Run YAML

```yaml
experiment:
  title: Allocator sweep
  question: Which allocator should OCaml and OxCaml use by default?
  metrics: [wall_time, max_rss]
  dimensions:
    compiler:  {kind: categorical, values: [ocaml, oxcaml]}
    allocator: {kind: categorical, default: glibc,
                values: [glibc, glibc_tuned, jemalloc, tcmalloc, mimalloc]}
  compare:
    # Each allocator vs glibc, within each compiler.
    - over: allocator
      baseline: glibc
    # OxCaml vs OCaml, at each allocator.
    - over: compiler
      baseline: ocaml

runtimes:
  ocaml-5.5.1:
    type: OCaml
    version: "5.5.1"
    dimensions: {compiler: ocaml}
  oxcaml-d9d9501:
    type: OxCaml
    commit: "d9d950179c6a1e93c54633f6fdb001edf01d3095"
    dimensions: {compiler: oxcaml}

modifiers:
  jemalloc:
    type: EnvVar
    var: LD_PRELOAD
    val: /usr/lib/x86_64-linux-gnu/libjemalloc.so.2
    dimension: allocator
  tcmalloc:   {..., dimension: allocator}
  mimalloc:   {..., dimension: allocator}
  glibc_mmap32m:
    type: EnvVar
    var: MALLOC_MMAP_THRESHOLD_
    val: "33554432"
  glibc_trim64m:
    type: EnvVar
    var: MALLOC_TRIM_THRESHOLD_
    val: "67108864"
  glibc_tuned:
    type: ModifierSet
    val: "glibc_mmap32m|glibc_trim64m"
    dimension: allocator

configs:
  - "ocaml-5.5.1"
  - "ocaml-5.5.1|glibc_tuned"
  - "ocaml-5.5.1|jemalloc"
  - ...
  - "oxcaml-d9d9501|mimalloc"
```

`glibc_mmap32m` and `glibc_trim64m` have no dimension: they are only used through `glibc_tuned`.

### Dimensions

The manifest records each config's values:

| config | compiler | allocator |
|---|---|---|
| `ocaml-5.5.1` | ocaml | glibc (default) |
| `ocaml-5.5.1\|glibc_tuned` | ocaml | glibc_tuned |
| `ocaml-5.5.1\|jemalloc` | ocaml | jemalloc |
| ... | | |
| `oxcaml-d9d9501\|mimalloc` | oxcaml | mimalloc |

All 10 configs have distinct values, so rule 5 holds.

### Views

- **allocator vs glibc**: `compiler` is matched, giving two groups. In the ocaml group, glibc_tuned, jemalloc, tcmalloc and mimalloc on OCaml are each compared with glibc on OCaml; the oxcaml group is the same on OxCaml.
- **compiler vs ocaml**: `allocator` is matched, giving five groups. In each, OxCaml is compared with OCaml under the same allocator.

To see only one allocator, edit `experiment.yml` and add a view:

```yaml
  # OxCaml vs OCaml, with tcmalloc only.
  - over: compiler
    baseline: ocaml
    fix: {allocator: tcmalloc}
```
