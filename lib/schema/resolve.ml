(** Dimensions and views of a run, resolved from its manifest and experiment
    (docs/EXPERIMENTS.md, sections 2 and 3).

    [resolve] checks a manifest's declared dimensions, or derives them when it
    declares none, and gives each config its value on every dimension. [views]
    checks an experiment's views against that, or infers them when it has none. *)

open Contract

type t = {
  dimensions : dimension_decl list;
  values : (string * dimensions) list;  (* config_id -> value per dimension; n/a = no key *)
}

let ( let* ) = Result.bind

let is_number = function `Int _ | `Intlit _ | `Float _ -> true | _ -> false

let to_float = function
  | `Int i -> Some (float_of_int i)
  | `Intlit s -> float_of_string_opt s
  | `Float f -> Some f
  | _ -> None

let value_equal a b =
  match (to_float a, to_float b) with
  | Some x, Some y -> x = y
  | _ -> a = b

let value_to_string = function
  | `String s -> s
  | `Bool b -> string_of_bool b
  | `Int i -> string_of_int i
  | `Float f -> Printf.sprintf "%g" f
  | v -> Yojson.Safe.to_string v

let dedup_values vs =
  List.fold_left (fun acc v -> if List.exists (value_equal v) acc then acc else acc @ [ v ]) [] vs

let distinct_values t (d : dimension_decl) =
  dedup_values (List.filter_map (fun (_, vs) -> List.assoc_opt d.name vs) t.values)

let is_constant t d = List.length (distinct_values t d) <= 1

let check_value (d : dimension_decl) v =
  match d.kind with
  | "categorical" -> (
      match v with
      | `String s when d.values = [] || List.mem s d.values -> Ok ()
      | `String s -> Error (Printf.sprintf "%S is not one of the values of %s" s d.name)
      | _ -> Error (Printf.sprintf "dimension %s is categorical, got %s" d.name (value_to_string v)))
  | "boolean" -> (
      match v with
      | `Bool _ -> Ok ()
      | _ -> Error (Printf.sprintf "dimension %s is boolean, got %s" d.name (value_to_string v)))
  | "numeric" ->
      if is_number v then Ok ()
      else Error (Printf.sprintf "dimension %s is numeric, got %s" d.name (value_to_string v))
  | k -> Error (Printf.sprintf "dimension %s has unknown kind %S" d.name k)

let all_ok f l = List.fold_left (fun acc x -> let* () = acc in f x) (Ok ()) l

let check_declared (m : manifest) =
  let decls = m.dimensions in
  let* () =
    all_ok
      (fun (d : dimension_decl) ->
        let* () =
          match List.filter (fun (e : dimension_decl) -> e.name = d.name) decls with
          | [ _ ] -> Ok ()
          | _ -> Error (Printf.sprintf "dimension %s is declared more than once" d.name)
        in
        let* () =
          if List.mem d.kind [ "categorical"; "boolean"; "numeric" ] then Ok ()
          else Error (Printf.sprintf "dimension %s has unknown kind %S" d.name d.kind)
        in
        let* () = match d.default with Some v -> check_value d v | None -> Ok () in
        if d.values <> [] && d.kind <> "categorical" then
          Error (Printf.sprintf "dimension %s: values are for categorical dimensions" d.name)
        else Ok ())
      decls
  in
  let resolve_config (c : config_descriptor) =
    let* () =
      all_ok
        (fun (k, v) ->
          match List.find_opt (fun (d : dimension_decl) -> d.name = k) decls with
          | None -> Error (Printf.sprintf "config %s: dimension %s is not declared" c.config_id k)
          | Some d -> (
              match check_value d v with
              | Ok () -> Ok ()
              | Error e -> Error (Printf.sprintf "config %s: %s" c.config_id e)))
        c.dimensions
    in
    let filled =
      List.filter_map
        (fun (d : dimension_decl) ->
          match List.assoc_opt d.name c.dimensions with
          | Some v -> Some (d.name, v)
          | None -> Option.map (fun v -> (d.name, v)) d.default)
        decls
    in
    Ok (c.config_id, filled)
  in
  let* values =
    List.fold_left
      (fun acc c ->
        let* acc = acc in
        let* v = resolve_config c in
        Ok (acc @ [ v ]))
      (Ok []) m.configs
  in
  let same a b =
    List.length a = List.length b
    && List.for_all (fun (k, v) -> match List.assoc_opt k b with Some w -> value_equal v w | None -> false) a
  in
  let rec distinct = function
    | [] -> Ok ()
    | (id, vs) :: rest -> (
        match List.find_opt (fun (_, ws) -> same vs ws) rest with
        | Some (id', _) ->
            Error
              (Printf.sprintf
                 "configs %s and %s have the same value on every dimension: something varies \
                  that no dimension names"
                 id id')
        | None -> distinct rest)
  in
  let* () = distinct values in
  Ok { dimensions = decls; values }

(* A manifest that declares no dimensions: a [runtime] dimension from the
   runtime names, plus one per key of the configs' [dimensions], with its kind
   taken from the values. Booleans (flag modifiers) default to false. *)
let derive (m : manifest) =
  let runtime_of (c : config_descriptor) =
    match c.runtime_name with Some n -> n | None -> c.runtime.kind ^ "-" ^ c.runtime.version
  in
  let runtimes =
    List.fold_left (fun acc c -> let r = runtime_of c in if List.mem r acc then acc else acc @ [ r ])
      [] m.configs
  in
  let runtime =
    { name = "runtime"; kind = "categorical"; values = runtimes; default = None; label = None;
      units = None }
  in
  let keys =
    List.fold_left
      (fun acc (c : config_descriptor) ->
        List.fold_left (fun acc (k, _) -> if List.mem k acc || k = "runtime" then acc else acc @ [ k ])
          acc c.dimensions)
      [] m.configs
  in
  let decl k =
    let vs = dedup_values (List.filter_map (fun (c : config_descriptor) -> List.assoc_opt k c.dimensions) m.configs) in
    let units = Option.map (fun (_, (_, u)) -> u)
        (List.find_opt (fun (_, (d, _)) -> d = k) Registry.dimension_of_modifier) in
    if List.for_all (function `Bool _ -> true | _ -> false) vs then
      { name = k; kind = "boolean"; values = []; default = Some (`Bool false); label = None; units = None }
    else if List.for_all is_number vs then
      { name = k; kind = "numeric"; values = []; default = None; label = None; units }
    else
      { name = k; kind = "categorical"; values = List.map value_to_string vs; default = None;
        label = None; units }
  in
  let decls = runtime :: List.map decl keys in
  let values =
    List.map
      (fun (c : config_descriptor) ->
        let own k =
          match List.assoc_opt k c.dimensions with
          | Some v ->
              let d = List.find (fun (d : dimension_decl) -> d.name = k) decls in
              Some (k, if d.kind = "categorical" then `String (value_to_string v) else v)
          | None -> (
              match (List.find (fun (d : dimension_decl) -> d.name = k) decls).default with
              | Some v -> Some (k, v)
              | None -> None)
        in
        (c.config_id, ("runtime", `String (runtime_of c)) :: List.filter_map own keys))
      m.configs
  in
  { dimensions = decls; values }

let resolve (m : manifest) : (t, string) result =
  if m.dimensions = [] then Ok (derive m) else check_declared m

let find_decl t name = List.find_opt (fun (d : dimension_decl) -> d.name = name) t.dimensions

let has_values t (want : dimensions) =
  List.exists
    (fun (_, vs) ->
      List.for_all (fun (k, v) -> match List.assoc_opt k vs with Some w -> value_equal v w | None -> false) want)
    t.values

let check_view t (v : view) =
  let name = String.concat ", " v.over in
  let* () =
    all_ok
      (fun d ->
        match find_decl t d with
        | None -> Error (Printf.sprintf "view over %s: dimension %s is not declared" name d)
        | Some decl when is_constant t decl ->
            Error (Printf.sprintf "view over %s: dimension %s has a single value" name d)
        | Some _ -> Ok ())
      v.over
  in
  let* () =
    match List.find_opt (fun d -> not (List.mem_assoc d v.baseline)) v.over with
    | Some d -> Error (Printf.sprintf "view over %s: baseline gives no value for %s" name d)
    | None -> (
        match List.find_opt (fun (k, _) -> not (List.mem k v.over)) v.baseline with
        | Some (k, _) -> Error (Printf.sprintf "view over %s: baseline names %s, which is not in over" name k)
        | None ->
            if has_values t v.baseline then Ok ()
            else Error (Printf.sprintf "view over %s: no config has the baseline values" name))
  in
  let* () =
    match List.find_opt (fun (k, _) -> List.mem k v.over) v.fix with
    | Some (k, _) -> Error (Printf.sprintf "view over %s: fix names %s, which is in over" name k)
    | None -> (
        match List.find_opt (fun (k, _) -> find_decl t k = None) v.fix with
        | Some (k, _) -> Error (Printf.sprintf "view over %s: fix names undeclared dimension %s" name k)
        | None ->
            if has_values t v.fix then Ok ()
            else Error (Printf.sprintf "view over %s: no config has the fix values" name))
  in
  Ok ()

(* One view per non-constant dimension, against its default, or else false, the
   first of its values, or its smallest value. *)
let infer_views t =
  List.filter_map
    (fun (d : dimension_decl) ->
      if is_constant t d then None
      else
        let present = distinct_values t d in
        let baseline =
          match d.default with
          | Some v when List.exists (value_equal v) present -> Some v
          | _ -> (
              match d.kind with
              | "boolean" when List.exists (value_equal (`Bool false)) present -> Some (`Bool false)
              | "categorical" -> (
                  match List.find_opt (fun s -> List.exists (value_equal (`String s)) present) d.values with
                  | Some s -> Some (`String s)
                  | None -> List.nth_opt present 0)
              | "numeric" ->
                  List.sort (fun a b -> compare (to_float a) (to_float b)) present |> fun l -> List.nth_opt l 0
              | _ -> List.nth_opt present 0)
        in
        Option.map (fun b -> { over = [ d.name ]; baseline = [ (d.name, b) ]; fix = []; title = None }) baseline)
    t.dimensions

(** The experiment's views, each checked, or the inferred ones when it has none.
    A view that selects no configs is dropped with a warning. *)
let views t (e : experiment) : (view list * string list, string) result =
  if e.compare = [] then Ok (infer_views t, [])
  else
    List.fold_left
      (fun acc v ->
        let* views, warnings = acc in
        let* () = check_view t v in
        if has_values t (v.fix @ v.baseline) then Ok (views @ [ v ], warnings)
        else
          Ok
            ( views,
              warnings
              @ [ Printf.sprintf "view over %s selects no configs; not rendered" (String.concat ", " v.over) ] ))
      (Ok ([], [])) e.compare
