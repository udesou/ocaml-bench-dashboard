(** The contract's vocabulary, exported to vocab.json for non-OCaml producers:

    - [dimension_of_modifier]: canonical dimension names for well-known runtime
      parameter modifiers. Producers use it for runs that declare no dimensions,
      and the service uses it for its sweep grammar.
    - [olly_field_map] / [perf_event_map] / [metric_catalog]: the raw->canonical
      metric mapping. Add a row to surface a new metric with no schema change
      (DATA_CONTRACT "Extending the contract").
    - [canonical_config_id]: the config identity recipe. *)

(* ------------------------------------------------------------------ *)
(* Modifier name -> (dimension key, unit)                              *)
(* ------------------------------------------------------------------ *)

let dimension_of_modifier : (string * (string * string)) list =
  [
    ("s", ("minor_heap", "words"));
    ("o", ("space_overhead", "pct"));
    ("M", ("custom_major_ratio", "pct"));
    ("m", ("custom_minor_ratio", "pct"));
    ("re", ("runtime_events_ring_log2", "log2_words"));
    ("md", ("max_domains", "count"));
    (* lavyek-scoped variants map to the SAME axes *)
    ("re_par", ("runtime_events_ring_log2", "log2_words"));
    ("md_par", ("max_domains", "count"));
    (* MMTk: GC plan and GC worker thread count, as name-value modifiers
       (plan-Bactrian, threads-1) *)
    ("plan", ("gc_plan", "name"));
    ("threads", ("gc_threads", "count"));
  ]

(* ------------------------------------------------------------------ *)
(* Canonical metric catalog: name -> (unit, layer, source)             *)
(* layer: 1 user-visible | 2 GC/runtime | 3 hardware  (roadmap Metrics) *)
(* ------------------------------------------------------------------ *)

let metric_catalog : (string * (string * int * string)) list =
  [
    ("wall_time", ("s", 1, "olly"));
    ("cpu_time", ("s", 1, "olly"));
    ("max_rss", ("KiB", 1, "olly"));
    ("mean_latency", ("ms", 1, "olly"));
    ("gc_overhead", ("pct", 2, "olly"));
    ("gc_time", ("s", 2, "olly"));
    ("minor_collections", ("count", 2, "olly"));
    ("major_collections", ("count", 2, "olly"));
    ("promoted_pct", ("pct", 2, "olly"));
    ("minor_words", ("words", 2, "olly"));
    ("major_words", ("words", 2, "olly"));
    ("instructions", ("count", 3, "perf"));
    ("cycles", ("count", 3, "perf"));
    ("page_faults", ("count", 3, "perf"));
    ("task_clock", ("ns", 3, "perf"));
  ]

(** olly raw field (dotted path into the olly object) -> canonical metric name. *)
let olly_field_map : (string * string) list =
  [
    ("wall_time", "wall_time");
    ("cpu_time", "cpu_time");
    ("gc_time", "gc_time");
    ("gc_overhead", "gc_overhead");
    ("max_rss_kb", "max_rss");
    ("mean_latency", "mean_latency");
    ("allocations.promoted_pct", "promoted_pct");
    ("allocations.minor_heap", "minor_words");
    ("allocations.major_heap", "major_words");
    ("collections.minor", "minor_collections");
    ("collections.major", "major_collections");
  ]

(** perf event name (as emitted by `perf stat -j`) -> canonical metric name. *)
let perf_event_map : (string * string) list =
  [
    ("instructions", "instructions");
    ("cycles", "cycles");
    ("page-faults", "page_faults");
    ("task-clock", "task_clock");
  ]

(* ------------------------------------------------------------------ *)
(* Source-tool compatibility (the bridge to external tools)            *)
(*                                                                     *)
(* Three DISTINCT version concepts — keep them apart:                  *)
(*   - Contract.schema_version : our canonical artifact contract       *)
(*   - manifest.tool_versions  : the ACTUAL tool binary versions,      *)
(*       recorded uniformly by the runner via `<tool> --version`       *)
(*       (provenance, one entry per tool, every run)                   *)
(*   - tool_supported_versions : the tool versions the maps above are  *)
(*       written against (below)                                       *)
(*                                                                     *)
(* Ingestion compares each recorded binary version against the         *)
(* supported set here, uniformly for every tool, and FAILS LOUD on an  *)
(* unsupported one rather than silently misparsing. Field-presence     *)
(* checks back this up (a metric named in a map but absent from the     *)
(* raw output is reported, never a silent null).                       *)
(*                                                                     *)
(* Breaking tool change: update the map(s), bump the entry here, and — *)
(* ONLY if it changes canonical metric names/units/semantics — bump    *)
(* Contract.schema_version. Otherwise it is absorbed here and consumers *)
(* never see it.                                                        *)
(* ------------------------------------------------------------------ *)

(** Supported *release* version prefixes per tool, matched (prefix) against the
    versions the runner records via `<tool> --version` in manifest.tool_versions.

    These are the tools' RELEASE versions — olly 0.5.x (runtime_events_tools),
    perf 6.x — NOT olly's self-stamped JSON output "version" field, which is a
    separate, coarser format version (see [olly_output_version_supported]). *)
let tool_supported_versions : (string * string list) list =
  [ ("olly", [ "0.5" ]); ("perf", [ "6" ]) ]

let tool_supported (tool : string) (version : string) : bool =
  let has_prefix p =
    String.length version >= String.length p && String.sub version 0 (String.length p) = p
  in
  match List.assoc_opt tool tool_supported_versions with
  | Some prefixes -> List.exists has_prefix prefixes
  | None -> false

(** Distinct from the release version above: olly self-stamps its JSON *output*
    with a top-level integer "version" — the format version of the gc-stats JSON,
    independent of the 0.5.x release number. The adapter checks this against the
    set below; the uniform guard is the release version.

    Both 1 and 2 are supported. Version 2 (olly `9e5b2d6`, "Don't crash on pauses
    greater than 10sec") added an [outliers] block for pauses beyond the
    histogram's range and made [max_latency] account for them; it changed no
    field that [olly_field_map] reads, so the maps above parse either version.
    Listing only 1 meant every run against a current olly tripped the adapter's
    "metrics may be misparsed" warning while in fact parsing correctly. *)
let olly_output_version_supported : int list = [ 1; 2 ]

(** Metrics a runtime release reports wrongly: (OCaml version, metrics, reason).
    Producers mark these metrics [invalid] with the reason. Only release
    versions match; a runtime built from a commit records no version. *)
let runtime_metric_bugs : (string * string list * string) list =
  [ ( "5.5.0",
      [ "minor_words"; "promoted_pct" ],
      "OCaml 5.5.0 reports minor allocation in bytes, not words (fixed in 5.5.1, ocaml/ocaml#14969)" ) ]

(* ------------------------------------------------------------------ *)
(* Canonical config_id: a content hash of the runtime and the identity *)
(* modifiers, so two conforming runners produce the same id for the    *)
(* same config and their data is joinable. Dimensions are derived from *)
(* the config and stay out of it.                                       *)
(* ------------------------------------------------------------------ *)

(* config_id canonicalization — deliberately a delimiter-joined string, NOT a
   JSON serialization, so any language reproduces it bit-identically without
   matching a JSON library's spacing/key-order/escaping quirks. The exact recipe
   is exported in vocab.json (config_id block) for non-OCaml producers.

   canonical = kind ⟨FS⟩ version ⟨FS⟩ (commit|"") ⟨FS⟩
               join(sorted(options), ",") ⟨FS⟩
               join(sorted(modifiers), ",")
   where FS = US (0x1f); config_id = "cfg_" ^ md5_hex(canonical). *)
let config_id_field_sep = "\x1f"
let config_id_list_sep = ","
let config_id_prefix = "cfg_"

let canonical_config_id (rt : Contract.runtime) (modifiers : string list) : string =
  let sorted_list l = String.concat config_id_list_sep (List.sort String.compare l) in
  let canonical =
    String.concat config_id_field_sep
      [ rt.kind; rt.version; (match rt.commit with Some c -> c | None -> "");
        sorted_list rt.options; sorted_list modifiers ]
  in
  config_id_prefix ^ Digest.to_hex (Digest.string canonical)
