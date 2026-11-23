(* ingest.ml — the CONTRACT-ONLY ingestor (boundary ③).

   Consumes ONLY data-contract artifacts: a contract directory (manifest.json
   and measurements/**/*.ndjson, from running-ng or its adapter) and the
   experiment.yml beside it. It has NO knowledge of the legacy on-disk layout,
   which lives entirely in the adapter.

   Its job is the read-side validation gate: parse, check the schema version,
   validate every record against the contract, and re-emit canonical JSON for
   downstream (the Observable data loaders). A non-conforming artifact fails
   loud (non-zero exit) rather than flowing through.

     ingest measurements <contract-dir>           -> validated Contract.measurement array
     ingest manifest     <contract-dir>           -> validated Contract.manifest
     ingest experiment   <contract-dir> [<yml>]   -> resolved dimensions, config values, views
*)

open Schema

let major v = match String.split_on_char '.' v with m :: _ -> m | [] -> v

let minor v =
  match String.split_on_char '.' v with _ :: n :: _ -> Option.value ~default:0 (int_of_string_opt n) | _ -> 0

let our_major = major Contract.schema_version

let check_version got =
  if major got <> our_major then (
    Printf.eprintf
      "FATAL: schema_version %s is incompatible with this ingestor (%s.x); refusing.\n%!" got
      our_major;
    exit 1)

let read_json path =
  if not (Sys.file_exists path) then (
    Printf.eprintf "FATAL: expected contract file not found: %s\n%!" path;
    exit 1);
  try Yojson.Safe.from_file path
  with e ->
    Printf.eprintf "FATAL: %s is not valid JSON: %s\n%!" path (Printexc.to_string e);
    exit 1

let fail_invalid what e =
  Printf.eprintf "FATAL: %s failed contract validation: %s\n%!" what e;
  exit 1

(* recursively collect *.ndjson under a directory (any nesting is allowed; the
   path is never parsed for meaning) *)
let rec ndjson_files dir =
  if not (Sys.file_exists dir) then []
  else
    Sys.readdir dir |> Array.to_list
    |> List.concat_map (fun e ->
           let p = Filename.concat dir e in
           if Sys.is_directory p then ndjson_files p
           else if Filename.check_suffix p ".ndjson" then [ p ]
           else [])

let read_lines path =
  let ic = open_in path in
  let rec loop acc =
    match input_line ic with
    | line -> loop (if String.trim line = "" then acc else line :: acc)
    | exception End_of_file -> close_in ic; List.rev acc
  in
  loop []

let identity (m : Contract.measurement) =
  String.concat "\x1f"
    [ m.run_id; m.config.config_id; m.benchmark.name; m.benchmark.suite; string_of_int m.invocation ]

(* merge a per-tool partial into an existing record of the same identity:
   union metrics (report a same-name clash across tools, keep first) + raw_ref *)
let merge (prev : Contract.measurement) (m : Contract.measurement) : Contract.measurement =
  let prev_names = List.map (fun (x : Contract.metric) -> x.name) prev.metrics in
  let new_metrics =
    List.filter
      (fun (x : Contract.metric) ->
        if List.mem x.name prev_names then (
          Printf.eprintf "WARN: duplicate metric %S for %s/%s inv %d; keeping first\n%!"
            x.name prev.run_id prev.benchmark.name prev.invocation;
          false)
        else true)
      m.metrics
  in
  let new_raw = List.filter (fun (k, _) -> not (List.mem_assoc k prev.raw_ref)) m.raw_ref in
  { prev with metrics = prev.metrics @ new_metrics; raw_ref = prev.raw_ref @ new_raw }

(* From 1.1 a config_id must be the canonical hash of the config's runtime and
   modifiers; earlier manifests hashed their dimensions instead. *)
let check_config_ids (m : Contract.manifest) =
  if minor m.schema_version >= 1 then
    List.iter
      (fun (c : Contract.config_descriptor) ->
        let expected = Registry.canonical_config_id c.runtime c.modifiers in
        if c.config_id <> expected then
          fail_invalid "manifest.json"
            (Printf.sprintf "config_id %s is not the canonical id of its runtime and modifiers (%s)"
               c.config_id expected))
      m.configs

let load_manifest dir =
  match Contract.manifest_of_yojson (read_json (Filename.concat dir "manifest.json")) with
  | Error e -> fail_invalid "manifest.json" e
  | Ok m -> (
      check_version m.schema_version;
      check_config_ids m;
      match Resolve.resolve m with
      | Ok r -> (m, r)
      | Error e -> fail_invalid "manifest.json" e)

let ingest_measurements dir =
  (* referential integrity needs the manifest's config set *)
  let man, _ = load_manifest dir in
  let known_configs = List.map (fun (c : Contract.config_descriptor) -> c.config_id) man.configs in
  let files = ndjson_files (Filename.concat dir "measurements") in
  if files = [] then fail_invalid "measurements/" "no *.ndjson files found";
  (* parse + validate + version-gate every record *)
  let records =
    List.concat_map
      (fun path ->
        List.mapi
          (fun i line ->
            match Contract.measurement_of_yojson (Yojson.Safe.from_string line) with
            | Ok m ->
                check_version m.Contract.schema_version;
                if not (List.mem m.config.config_id known_configs) then
                  fail_invalid
                    (Printf.sprintf "%s:%d" (Filename.basename path) (i + 1))
                    (Printf.sprintf "config_id %s not in manifest" m.config.config_id);
                m
            | Error e -> fail_invalid (Printf.sprintf "%s:%d" (Filename.basename path) (i + 1)) e
            | exception e -> fail_invalid (Printf.sprintf "%s:%d" (Filename.basename path) (i + 1)) (Printexc.to_string e))
          (read_lines path))
      files
  in
  (* merge partials by identity, preserving first-seen order *)
  let tbl = Hashtbl.create 4096 and order = ref [] in
  List.iter
    (fun m ->
      let k = identity m in
      match Hashtbl.find_opt tbl k with
      | None -> Hashtbl.add tbl k m; order := k :: !order
      | Some prev -> Hashtbl.replace tbl k (merge prev m))
    records;
  let merged = List.rev_map (Hashtbl.find tbl) !order in
  Printf.eprintf "ingest: %d partial record(s) across %d file(s) -> %d merged measurement(s)\n%!"
    (List.length records) (List.length files) (List.length merged);
  print_string (Yojson.Safe.pretty_to_string (`List (List.map Contract.measurement_to_yojson merged)))

let ingest_manifest dir =
  let m, _ = load_manifest dir in
  print_string (Yojson.Safe.pretty_to_string (Contract.manifest_to_yojson m))

(* YAML has one number type; integral values become JSON ints so they compare
   equal to the manifest's. *)
let rec json_of_yaml : Yaml.value -> Yojson.Safe.t = function
  | `Null -> `Null
  | `Bool b -> `Bool b
  | `Float f when Float.is_integer f && Float.abs f < 1e15 -> `Int (int_of_float f)
  | `Float f -> `Float f
  | `String s -> `String s
  | `A l -> `List (List.map json_of_yaml l)
  | `O kvs -> `Assoc (List.map (fun (k, v) -> (k, json_of_yaml v)) kvs)

let load_experiment path : Contract.experiment =
  if not (Sys.file_exists path) then
    { schema_version = None; title = None; question = None; metrics = []; compare = [] }
  else
    let text = In_channel.with_open_bin path In_channel.input_all in
    match Yaml.of_string text with
    | Error (`Msg e) -> fail_invalid path e
    | Ok y -> (
        match Contract.experiment_of_yojson (json_of_yaml y) with
        | Error e -> fail_invalid path e
        | Ok e ->
            Option.iter check_version e.schema_version;
            e)

let ingest_experiment dir path =
  let path = Option.value path ~default:(Filename.concat dir "../experiment.yml") in
  let _, r = load_manifest dir in
  let e = load_experiment path in
  match Resolve.views r e with
  | Error err -> fail_invalid (Filename.basename path) err
  | Ok (views, warnings) ->
      List.iter (Printf.eprintf "WARN: %s\n%!") warnings;
      let opt k = function Some s -> [ (k, `String s) ] | None -> [] in
      print_string
        (Yojson.Safe.pretty_to_string
           (`Assoc
             (opt "title" e.title @ opt "question" e.question
             @ [ ("metrics", `List (List.map (fun s -> `String s) e.metrics));
                 ("dimensions", `List (List.map Contract.dimension_decl_to_yojson r.dimensions));
                 ("configs", `Assoc (List.map (fun (id, vs) -> (id, `Assoc vs)) r.values));
                 ("compare", `List (List.map Contract.view_to_yojson views)) ])))

let () =
  match Sys.argv with
  | [| _; "measurements"; dir |] -> ingest_measurements dir
  | [| _; "manifest"; dir |] -> ingest_manifest dir
  | [| _; "experiment"; dir |] -> ingest_experiment dir None
  | [| _; "experiment"; dir; path |] -> ingest_experiment dir (Some path)
  | _ ->
      prerr_endline "usage: ingest {measurements|manifest|experiment} <contract-dir> [<experiment.yml>]";
      exit 2
