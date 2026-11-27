(** Benchmarking data contract — canonical OCaml types.

    OCaml is the source of truth (see docs/DATA_CONTRACT.md); a
    JSON Schema is generated from these types for non-OCaml consumers such as the
    Python running-ng validator.

    Every artifact type here has [to_yojson] / [of_yojson] (via
    ppx_deriving_yojson). [of_yojson] doubles as the validator: a record that
    does not parse is not conformant.

    Open/flexible parts of the contract — [dimensions], [selector], string maps —
    are represented as JSON objects with hand-written converters so the wire
    shape is exactly `{ "space_overhead": 80, … }` rather than a derived
    encoding. This is deliberate: the wire format *is* the contract. *)

let schema_version = "1.1"

(* ------------------------------------------------------------------ *)
(* Flexible JSON building blocks (exact object encodings)              *)
(* ------------------------------------------------------------------ *)

type json = Yojson.Safe.t

let json_to_yojson (j : json) : Yojson.Safe.t = j
let json_of_yojson (j : Yojson.Safe.t) : (json, string) result = Ok j

(** A config's value on each dimension, e.g. {"allocator": "jemalloc",
    "minor_heap": 262144}. A config with no value on a dimension has no key for
    it. See docs/EXPERIMENTS.md. *)
type dimensions = (string * json) list

let dimensions_to_yojson (d : dimensions) : Yojson.Safe.t = `Assoc d
let dimensions_of_yojson : Yojson.Safe.t -> (dimensions, string) result =
  function `Assoc l -> Ok l | _ -> Error "dimensions: expected object"

(** A string->string map serialized as a JSON object (tool_versions, raw_ref). *)
type str_map = (string * string) list

let str_map_to_yojson (m : str_map) : Yojson.Safe.t =
  `Assoc (List.map (fun (k, v) -> (k, `String v)) m)
let str_map_of_yojson : Yojson.Safe.t -> (str_map, string) result = function
  | `Assoc l -> (
      try Ok (List.map (function k, `String v -> (k, v) | _ -> raise Exit) l)
      with Exit -> Error "str_map: expected string values")
  | _ -> Error "str_map: expected object"

(** A string->int map serialized as a JSON object (machine.cpu_kinds). *)
type int_map = (string * int) list

let int_map_to_yojson (m : int_map) : Yojson.Safe.t =
  `Assoc (List.map (fun (k, v) -> (k, `Int v)) m)
let int_map_of_yojson : Yojson.Safe.t -> (int_map, string) result = function
  | `Assoc l -> (
      try Ok (List.map (function k, `Int v -> (k, v) | _ -> raise Exit) l)
      with Exit -> Error "int_map: expected integer values")
  | _ -> Error "int_map: expected object"

(** A comparison selector: field path -> required value, e.g.
    {"runtime.version": "5.4.1", "space_overhead": 80}. *)
type selector = (string * json) list

let selector_to_yojson (s : selector) : Yojson.Safe.t = `Assoc s
let selector_of_yojson : Yojson.Safe.t -> (selector, string) result =
  function `Assoc l -> Ok l | _ -> Error "selector: expected object"

(* JSON Schema fragments for the hand-written flex types. ppx_deriving_jsonschema
   resolves a field of type [t] by referencing [t_jsonschema], so these make the
   generated schema complete without the deriver understanding our encodings. *)
let json_jsonschema : Yojson.Safe.t = `Assoc []  (* {} = any *)
let dimensions_jsonschema : Yojson.Safe.t =
  `Assoc [ ("type", `String "object") ]
let str_map_jsonschema : Yojson.Safe.t =
  `Assoc
    [ ("type", `String "object");
      ("additionalProperties", `Assoc [ ("type", `String "string") ]) ]
let int_map_jsonschema : Yojson.Safe.t =
  `Assoc
    [ ("type", `String "object");
      ("additionalProperties", `Assoc [ ("type", `String "integer") ]) ]
let selector_jsonschema : Yojson.Safe.t = `Assoc [ ("type", `String "object") ]

(* ------------------------------------------------------------------ *)
(* Config descriptor: identity of HOW a benchmark was run              *)
(* ------------------------------------------------------------------ *)

type runtime = {
  kind : string;                         (* "OCaml" | "OxCaml" | "OCamlMMTk" *)
  version : string;                      (* explicit — never peeled off a name *)
  commit : string option; [@default None]
  options : string list; [@default []]   (* ["frame-pointers"; "flambda"] *)
}
[@@deriving yojson, jsonschema]

type config_descriptor = {
  config_id : string;                    (* Registry.canonical_config_id runtime modifiers *)
  runtime : runtime;
  modifiers : string list; [@default []] (* modifier tokens that are part of identity *)
  dimensions : dimensions; [@default []] (* derived from the config, not part of config_id *)
  tools : string list; [@default []]
  (* advisory provenance — running-ng spellings; consumers must not depend on these *)
  runtime_name : string option; [@key "_runtime_name"] [@jsonschema.key "_runtime_name"] [@default None]
  (* every modifier applied, measurement_only ones included *)
  all_modifiers : string list; [@key "_modifiers"] [@jsonschema.key "_modifiers"] [@default []]
}
[@@deriving yojson, jsonschema]

(* ------------------------------------------------------------------ *)
(* Measurement record: one per invocation, the linchpin               *)
(* ------------------------------------------------------------------ *)

type metric = {
  name : string;
  value : float;
  unit_ : string; [@key "unit"] [@jsonschema.key "unit"]
  source : string;                       (* tool provenance: "olly" | "perf" | … *)
  layer : int;                           (* 1 user-visible | 2 GC | 3 hardware *)
  (* set when the tool reported this invocation as unreliable; the value is
     kept for inspection but is not data *)
  invalid : string option; [@default None]
}
[@@deriving yojson, jsonschema]

type benchmark_ref = {
  name : string;
  suite : string;
  tags : string list; [@default []]
}
[@@deriving yojson, jsonschema]

type config_ref = { config_id : string } [@@deriving yojson, jsonschema]

type measurement = {
  schema_version : string;  (* mandatory: always emitted, required on parse *)
  run_id : string;
  benchmark : benchmark_ref;
  config : config_ref;
  invocation : int;
  metrics : metric list;
  raw_ref : str_map; [@default []]
}
[@@deriving yojson, jsonschema]

(* ------------------------------------------------------------------ *)
(* Comparison declaration: inter / intra / both. Deprecated by views   *)
(* in experiment.yml ([experiment]); the current pages still read it.  *)
(* ------------------------------------------------------------------ *)

type comparison = {
  kind : string;                         (* "inter" | "intra" | "both" *)
  label : string option; [@default None]
  over : json option; [@default None]    (* "runtime" | ["space_overhead"; …] *)
  mode : string option; [@default None]  (* "pairwise" | "cartesian" *)
  baseline : selector option; [@default None]
  variants : selector list option; [@default None]
  fix : selector option; [@default None]
  baseline_at : selector option; [@default None]
}
[@@deriving yojson, jsonschema]

(* ------------------------------------------------------------------ *)
(* Dimensions declared by a run (docs/EXPERIMENTS.md, section 2)       *)
(* ------------------------------------------------------------------ *)

type dimension_decl = {
  name : string;
  kind : string;                         (* "categorical" | "boolean" | "numeric" *)
  values : string list; [@default []]    (* categorical: allowed values, display order *)
  default : json option; [@default None] (* without one, a config with no value is n/a *)
  label : string option; [@default None]
  units : string option; [@default None]
}
[@@deriving yojson, jsonschema]

(* ------------------------------------------------------------------ *)
(* Run manifest: one per run                                           *)
(* ------------------------------------------------------------------ *)

type machine = {
  hostname : string;
  cpu_model : string option; [@default None]
  cores : int option; [@default None]
  kernel : string option; [@default None]
  governor : string option; [@default None]
  isolcpus : string option; [@default None]
  turbo : bool option; [@default None]
  (* Topology provenance. Two results from the same cpu_model are not
     comparable if one ran on a hybrid part's E-cores or spanned sockets, and
     nothing else in the manifest would show it. All optional: a producer fills
     in as far as its platform allows and stays silent about the rest. *)
  cpu_isolation : string option; [@default None]  (* isolcpus|irqaffinity|topology|none *)
  physical_cores : int option; [@default None]
  threads_per_core : int option; [@default None]
  numa_nodes : int option; [@default None]
  sockets : int option; [@default None]
  cpu_kinds : int_map; [@default []]              (* e.g. {"P": 8, "E": 16} *)
}
[@@deriving yojson, jsonschema]

(* What a benchmark binary was built from, read from its build stamp: one per
   (benchmark, config) that ran. In a git repository, [source] (origin URL) and
   [commit], and [dirty] (hash of uncommitted changes in the benchmark's
   directory) when there are any; outside git, [content] (hash of its files). *)
type build = {
  benchmark : benchmark_ref;
  config : config_ref;
  runtime_build : string;            (* the runtime's opam root, or its compiler *)
  source : string option; [@default None]
  commit : string option; [@default None]
  dirty : string option; [@default None]
  content : string option; [@default None]
}
[@@deriving yojson, jsonschema]

type manifest = {
  schema_version : string;  (* mandatory: always emitted, required on parse *)
  run_id : string;
  created_at : string;                   (* ISO-8601 *)
  machine : machine;
  tool_versions : str_map; [@default []]
  configs : config_descriptor list; [@default []]
  dimensions : dimension_decl list; [@default []]  (* empty: derived from the configs *)
  comparisons : comparison list; [@default []]
  benchmarks : benchmark_ref list; [@default []]
  builds : build list; [@default []]
  (* advisory provenance — how these artifacts were produced, e.g.
     "running-ng 1.3 (native)" or "adapter 0.1 (from legacy)". Lets a consumer
     tell natively-emitted data from adapted data. *)
  produced_by : string option; [@key "_produced_by"] [@jsonschema.key "_produced_by"] [@default None]
}
[@@deriving yojson, jsonschema]

(* ------------------------------------------------------------------ *)
(* Benchmark registry entry: identity of a workload                   *)
(* ------------------------------------------------------------------ *)

type benchmark_entry = {
  name : string;
  suite : string;
  path : string;
  args : string list; [@default []]
  tags : string list; [@default []]
  build_model : string;                  (* "switch" | "monorepo" *)
}
[@@deriving yojson, jsonschema]

(* ------------------------------------------------------------------ *)
(* Experiment (experiment.yml): how a run is read, editable afterwards *)
(* (docs/EXPERIMENTS.md, sections 1 and 3)                             *)
(* ------------------------------------------------------------------ *)

(* A view compares configs along the dimensions in [over], each against the
   [baseline] config of its group. On the wire [over] is one name or a list, and
   [baseline] a bare value when [over] is one name; both are read into lists. *)
type view = {
  over : string list;
  baseline : dimensions;
  fix : dimensions;
  title : string option;
}

let view_to_yojson (v : view) : Yojson.Safe.t =
  `Assoc
    ([ ("over", `List (List.map (fun d -> `String d) v.over));
       ("baseline", `Assoc v.baseline) ]
    @ (if v.fix = [] then [] else [ ("fix", `Assoc v.fix) ])
    @ match v.title with Some t -> [ ("title", `String t) ] | None -> [])

let view_of_yojson : Yojson.Safe.t -> (view, string) result =
  let ( let* ) = Result.bind in
  function
  | `Assoc l ->
      let* () =
        match List.find_opt (fun (k, _) -> not (List.mem k [ "over"; "baseline"; "fix"; "title" ])) l with
        | Some (k, _) -> Error ("view: unknown field " ^ k)
        | None -> Ok ()
      in
      let* over =
        match List.assoc_opt "over" l with
        | Some (`String d) -> Ok [ d ]
        | Some (`List (_ :: _ as ds)) when List.for_all (function `String _ -> true | _ -> false) ds ->
            Ok (List.map (function `String d -> d | _ -> assert false) ds)
        | _ -> Error "view.over: expected a dimension name or a non-empty list of them"
      in
      let* baseline =
        match (List.assoc_opt "baseline" l, over) with
        | Some (`Assoc m), _ -> Ok m
        | Some ((`String _ | `Int _ | `Float _ | `Bool _) as v), [ d ] -> Ok [ (d, v) ]
        | Some _, [ _ ] -> Error "view.baseline: expected a value or a map"
        | Some _, _ -> Error "view.baseline: expected a map, one value per dimension in over"
        | None, _ -> Error "view.baseline: missing"
      in
      let* fix =
        match List.assoc_opt "fix" l with
        | None -> Ok []
        | Some (`Assoc m) -> Ok m
        | Some _ -> Error "view.fix: expected a map"
      in
      let* title =
        match List.assoc_opt "title" l with
        | None -> Ok None
        | Some (`String t) -> Ok (Some t)
        | Some _ -> Error "view.title: expected a string"
      in
      Ok { over; baseline; fix; title }
  | _ -> Error "view: expected object"

let view_jsonschema : Yojson.Safe.t =
  `Assoc
    [ ("type", `String "object");
      ("additionalProperties", `Bool false);
      ("required", `List [ `String "over"; `String "baseline" ]);
      ( "properties",
        `Assoc
          [ ( "over",
              `Assoc
                [ ( "anyOf",
                    `List
                      [ `Assoc [ ("type", `String "string") ];
                        `Assoc
                          [ ("type", `String "array");
                            ("items", `Assoc [ ("type", `String "string") ]);
                            ("minItems", `Int 1) ] ] ) ] );
            ("baseline", `Assoc []);
            ("fix", `Assoc [ ("type", `String "object") ]);
            ("title", `Assoc [ ("type", `String "string") ]) ] ) ]

type experiment = {
  (* optional: the file is written by the producer but may be edited by hand *)
  schema_version : string option; [@default None]
  title : string option; [@default None]
  question : string option; [@default None]
  metrics : string list; [@default []]
  compare : view list; [@default []]  (* empty: views are inferred *)
}
[@@deriving yojson, jsonschema]
