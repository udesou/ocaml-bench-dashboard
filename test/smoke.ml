(* Smoke test: build contract values, serialize, validate by re-parsing, and
   show the wire shapes + a canonical config_id. Not a real test suite yet. *)
open Schema

let runtime : Contract.runtime =
  { kind = "OCaml"; version = "5.6.0+trunk"; commit = Some "cfb30145"; options = [] }

let modifiers = [ "s-524288"; "jemalloc" ]

let config_id = Registry.canonical_config_id runtime modifiers

let cfg : Contract.config_descriptor =
  { config_id; runtime; modifiers;
    dimensions = [ ("allocator", `String "jemalloc"); ("minor_heap", `Int 524288) ];
    tools = [ "perf"; "olly" ];
    runtime_name = Some "ocaml-trunk-cfb30145";
    all_modifiers = [ "perf_grp1"; "s-524288"; "jemalloc" ] }

let m : Contract.measurement =
  { schema_version = Contract.schema_version;
    run_id = "monolith-2026-05-25-Mon-102618";
    benchmark = { name = "cpdf_scale"; suite = "macro-cpdf-monorepo"; tags = [ "macro" ] };
    config = { config_id };
    invocation = 3;
    metrics =
      [ { name = "wall_time"; value = 13.02; unit_ = "s"; source = "olly"; layer = 1; invalid = None };
        { name = "instructions"; value = 2.09e11; unit_ = "count"; source = "perf"; layer = 3; invalid = None } ];
    raw_ref = [ ("olly", "olly_cpdf_scale.….json#L3") ] }

let () =
  Printf.printf "config_id = %s\n\n" config_id;
  Printf.printf "== config_descriptor ==\n%s\n\n"
    (Yojson.Safe.pretty_to_string (Contract.config_descriptor_to_yojson cfg));
  Printf.printf "== measurement ==\n%s\n\n"
    (Yojson.Safe.pretty_to_string (Contract.measurement_to_yojson m));
  (* validate by re-parsing *)
  let round = Contract.measurement_of_yojson (Contract.measurement_to_yojson m) in
  (match round with
   | Ok _ -> print_endline "measurement round-trip: OK (valid)"
   | Error e -> Printf.printf "measurement round-trip: INVALID: %s\n" e);
  (* a deliberately malformed record must be rejected loudly *)
  let bad = `Assoc [ ("run_id", `String "x") ] in
  (match Contract.measurement_of_yojson bad with
   | Ok _ -> print_endline "BUG: malformed record accepted"
   | Error e -> Printf.printf "malformed record rejected: %s\n" e)

(* manifest.builds is optional: manifests from before it still parse *)
let () =
  let machine : Contract.machine =
    match Contract.machine_of_yojson (`Assoc [ ("hostname", `String "monolith") ]) with
    | Ok mach -> mach
    | Error e -> failwith e
  in
  let build : Contract.build =
    { benchmark = m.benchmark; config = m.config;
      runtime_build = "ocaml-46e1c324fb9e-d9ed8b0aca1b";
      source = Some "https://github.com/ocaml-bench/macro-benches";
      commit = Some "b0a36fbba23a1368b8eb977f10445eea75f683e1";
      dirty = None; content = None }
  in
  let man : Contract.manifest =
    { schema_version = Contract.schema_version; run_id = m.run_id;
      created_at = "2026-11-13T01:23:39Z"; machine; tool_versions = [];
      configs = [ cfg ]; dimensions = []; comparisons = []; benchmarks = [ m.benchmark ];
      builds = [ build ]; produced_by = None }
  in
  let fail msg = prerr_endline msg; exit 1 in
  Printf.printf "\n== manifest.builds ==\n%s\n"
    (Yojson.Safe.pretty_to_string (Contract.build_to_yojson build));
  (match Contract.manifest_of_yojson (Contract.manifest_to_yojson man) with
   | Ok back when back.builds = [ build ] -> print_endline "manifest with builds: OK"
   | Ok _ -> fail "manifest with builds: builds lost"
   | Error e -> fail ("manifest with builds: INVALID: " ^ e));
  let without = Contract.manifest_to_yojson { man with builds = [] } in
  (match without with
   | `Assoc l when List.mem_assoc "builds" l -> fail "empty builds serialized"
   | _ -> ());
  (match Contract.manifest_of_yojson without with
   | Ok back when back.builds = [] -> print_endline "manifest without builds: OK"
   | _ -> fail "manifest without builds rejected");
  match Contract.build_of_yojson (`Assoc [ ("runtime_build", `String "x") ]) with
  | Ok _ -> fail "BUG: build without benchmark/config accepted"
  | Error e -> Printf.printf "malformed build rejected: %s\n" e

let fail msg = prerr_endline msg; exit 1

(* config_id ignores modifier order *)
let () =
  if Registry.canonical_config_id runtime (List.rev modifiers) <> config_id then
    fail "config_id depends on modifier order"

(* a manifest from before modifiers and declared dimensions still parses and
   gets derived dimensions *)
let () =
  let old =
    Yojson.Safe.from_string
      {|{"schema_version":"1.0","run_id":"r","created_at":"t","machine":{"hostname":"h"},
         "configs":[
           {"config_id":"cfg_a","runtime":{"kind":"OCaml","version":"5.5.1"},
            "_runtime_name":"ocaml-5.5.1","_modifiers":["perf_grp1"]},
           {"config_id":"cfg_b","runtime":{"kind":"OCaml","version":"5.5.1"},
            "dimensions":{"jemalloc":true},
            "_runtime_name":"ocaml-5.5.1","_modifiers":["perf_grp1","jemalloc"]}]}|}
  in
  match Contract.manifest_of_yojson old with
  | Error e -> fail ("1.0 manifest rejected: " ^ e)
  | Ok man -> (
      match Resolve.resolve man with
      | Ok r when List.map (fun (d : Contract.dimension_decl) -> d.name) r.dimensions = [ "runtime"; "jemalloc" ]
                  && List.assoc "cfg_a" r.values = [ ("runtime", `String "ocaml-5.5.1"); ("jemalloc", `Bool false) ] ->
          print_endline "1.0 manifest, derived dimensions: OK"
      | Ok _ -> fail "1.0 manifest: unexpected derived dimensions"
      | Error e -> fail ("1.0 manifest: " ^ e))

(* declared dimensions: two configs that no dimension tells apart are an error *)
let () =
  let allocator : Contract.dimension_decl =
    { name = "allocator"; kind = "categorical"; values = [ "glibc"; "jemalloc" ];
      default = Some (`String "glibc"); label = None; units = None }
  in
  let cfg_of id dims = { cfg with config_id = id; dimensions = dims } in
  let man ds cs =
    match Contract.manifest_of_yojson (`Assoc [ ("schema_version", `String "1.1"); ("run_id", `String "r");
        ("created_at", `String "t"); ("machine", `Assoc [ ("hostname", `String "h") ]) ]) with
    | Ok m -> { m with dimensions = ds; configs = cs }
    | Error e -> fail e
  in
  (match Resolve.resolve (man [ allocator ] [ cfg_of "a" []; cfg_of "b" [ ("allocator", `String "jemalloc") ] ]) with
   | Ok r when List.assoc "a" r.values = [ ("allocator", `String "glibc") ] -> print_endline "declared dimensions: OK"
   | Ok _ -> fail "declared dimensions: default not applied"
   | Error e -> fail ("declared dimensions: " ^ e));
  (match Resolve.resolve (man [ allocator ] [ cfg_of "a" []; cfg_of "b" [ ("allocator", `String "glibc") ] ]) with
   | Error e -> Printf.printf "indistinguishable configs rejected: %s\n" e
   | Ok _ -> fail "BUG: indistinguishable configs accepted");
  match Resolve.resolve (man [ allocator ] [ cfg_of "a" [ ("allocator", `String "hoard") ] ]) with
  | Error e -> Printf.printf "undeclared value rejected: %s\n" e
  | Ok _ -> fail "BUG: undeclared value accepted"

(* a view's short form reads into the long one *)
let () =
  let short = Yojson.Safe.from_string {|{"over":"allocator","baseline":"glibc"}|} in
  let long = Yojson.Safe.from_string {|{"over":["allocator"],"baseline":{"allocator":"glibc"}}|} in
  match (Contract.view_of_yojson short, Contract.view_of_yojson long) with
  | Ok a, Ok b when a = b && Contract.view_of_yojson (Contract.view_to_yojson a) = Ok a ->
      print_endline "view short and long forms: OK"
  | _ -> fail "view short and long forms differ"
