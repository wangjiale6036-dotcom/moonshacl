///|
/// JSON is a transport boundary. All graph/shape/transaction logic runs in MoonBit.
#export_name("request")
pub fn request(input : String) -> String {
  request_checked(input) catch {
    @moonshacl.ValidationFailure(message) =>
      error("validation-failure", message)
  }
}

///|
fn request_checked(input : String) -> String raise @moonshacl.ValidationFailure {
  let json = @json.parse(input) catch {
    _ => return error("request-error", "Invalid JSON request")
  }
  let fields = match json {
    Object(m) => m
    _ => return error("request-error", "Request must be a JSON object")
  }
  for name in ["operation", "shapesBase", "dataBase"] {
    if fields.get(name) is Some(value) && !(value is String(_)) {
      return error("request-error", name + " must be a string")
    }
  }
  if fields.get("strict") is Some(value) && !(value is True || value is False) {
    return error("request-error", "strict must be a boolean")
  }
  let get = fn(name : String, fallback : String) -> String {
    match json {
      Object(m) =>
        match m.get(name) {
          Some(String(s)) => s
          _ => fallback
        }
      _ => fallback
    }
  }
  let operation = get("operation", "validate")
  if !["audit", "validate", "preview", "update"].contains(operation) {
    return error("request-error", "Unknown operation")
  }
  let transaction = operation == "preview" || operation == "update"
  if !transaction && (fields.contains("steps") || fields.contains("policy")) {
    return error("request-error", "steps and policy require preview or update")
  }
  if fields.contains("steps") &&
    (fields.contains("additions") || fields.contains("removals")) {
    return error("request-error", "use either steps or additions/removals")
  }
  let required = if operation == "audit" {
    ["shapes"]
  } else if operation == "validate" || fields.contains("steps") {
    ["shapes", "data"]
  } else {
    ["shapes", "data", "additions", "removals"]
  }
  for name in required {
    if !(fields.get(name) is Some(String(_))) {
      return error("request-error", "Required string field: " + name)
    }
  }
  let shapes = match
    @turtle.parse(
      get("shapes", ""),
      base=get("shapesBase", "https://moonshacl.invalid/shapes/"),
      scope="shapes-",
    ) {
    Ok(g) => g
    Err(e) => return error("parse-error", e.join("\n"))
  }
  let data = match
    @turtle.parse(
      get("data", ""),
      base=get("dataBase", "https://moonshacl.invalid/data/"),
      scope="data-",
    ) {
    Ok(g) => g
    Err(e) => return error("parse-error", e.join("\n"))
  }
  let resources : Map[String, @moonshacl.Graph] = Map([])
  match fields.get("resources") {
    None => ()
    Some(Object(items)) => {
      let mut index = 0
      for iri, value in items {
        let text = match value {
          String(text) => text
          _ =>
            return error(
              "request-error", "resources must map IRIs to Turtle strings",
            )
        }
        if iri == get("shapesBase", "https://moonshacl.invalid/shapes/") {
          if text != get("shapes", "") {
            return error(
              "resource-error",
              "Resource map conflicts with the already loaded root shapes document: " +
              iri,
            )
          }
          continue
        }
        match
          @turtle.parse(
            text,
            base=iri,
            scope="resource-" + index.to_string() + "-",
          ) {
          Ok(graph) => resources[iri] = graph
          Err(e) => return error("parse-error", iri + ": " + e.join("\n"))
        }
        index = index + 1
      }
    }
    Some(_) => return error("request-error", "resources must be an object")
  }
  let shapes = match
    @moonshacl.load_shapes(
      shapes,
      data,
      resources,
      root_iri=Some(get("shapesBase", "https://moonshacl.invalid/shapes/")),
    ) {
    Ok(graph) => graph
    Err(message) => return error("resource-error", message)
  }
  let strict = fields.get("strict") is Some(True)
  let implicit_timezone = match fields.get("implicitTimezoneMinutes") {
    None => None
    Some(Number(n, ..)) if n >= -840 && n <= 840 && n == n.to_int().to_double() =>
      Some(n.to_int())
    Some(_) =>
      return error(
        "request-error", "implicitTimezoneMinutes must be an integer between -840 and 840",
      )
  }
  let plan = match @moonshacl.compile(shapes, strict~, implicit_timezone~) {
    Ok(p) => p
    Err(e) => {
      let response : Json = {
        "status": "unsupported-or-invalid-shapes",
        "problems": Json::array(e.map(p => p.to_json())),
      }
      return response.stringify()
    }
  }
  if operation == "audit" {
    let result : Json = {
      "status": "supported",
      "portability": Json::array(shapes.portability(data).map(p => p.to_json())),
      "shapeTriples": shapes.size(),
      "shapesRdf": shapes.to_ntriples(),
      "dataRdf": data.to_ntriples(),
      "diagnostics": Json::array(plan.diagnostics().map(p => p.to_json())),
      "parameters": Json::array(
        @moonshacl.supported_parameters().map(Json::string),
      ),
    }
    return result.stringify()
  }
  if operation == "validate" {
    let report = plan.validate(data)
    let result : Json = {
      "status": "validated",
      "diagnostics": Json::array(plan.diagnostics().map(p => p.to_json())),
      "report": report.to_json(),
      "reportRdf": report.to_graph().to_ntriples(),
    }
    return result.stringify()
  }
  let mut protect_targets = false
  let mut nonempty = false
  let required_targets : Array[(@moonshacl.Term, @moonshacl.Term)] = []
  match fields.get("policy") {
    None => ()
    Some(Object(config)) =>
      for k, value in config {
        match (k, value) {
          ("protectTargets", True) => protect_targets = true
          ("nonempty", True) => nonempty = true
          ("protectTargets", False) | ("nonempty", False) => ()
          ("requiredTargets", Array(pairs)) =>
            for pair in pairs {
              guard pair is Object(item) else {
                return error("request-error", "expected required target object")
              }
              match (item.get("shape"), item.get("focus")) {
                (Some(String(shape)), Some(String(focus))) if item.length() == 2 &&
                  shape.contains(":") &&
                  focus.contains(":") =>
                  required_targets.push(
                    (@moonshacl.Iri(shape), @moonshacl.Iri(focus)),
                  )
                _ =>
                  return error(
                    "request-error", "required targets need shape and focus IRIs",
                  )
              }
            }
          _ => return error("request-error", "invalid policy field: " + k)
        }
      }
    _ => return error("request-error", "policy must be an object")
  }
  let session = @moonshacl.Session::new(plan, data)
  let draft = session.draft(protect_targets~, nonempty~, required_targets~)
  let steps : Array[Json] = match fields.get("steps") {
    None =>
      [{ "additions": get("additions", ""), "removals": get("removals", "") }]
    Some(Array(items)) => items
    _ => return error("request-error", "steps must be an array")
  }
  for index, step in steps {
    let label = "Step " + (index + 1).to_string() + ": "
    guard step is Object(edit) &&
      edit.length() == 2 &&
      edit.get("additions") is Some(String(additions)) &&
      edit.get("removals") is Some(String(removals)) else {
      return error(
        "request-error",
        label + "expected additions and removals strings",
      )
    }
    let changes = []
    for (side, text) in [("additions", additions), ("removals", removals)] {
      let triples = match
        @turtle.parse(
          text,
          base=get("dataBase", "https://moonshacl.invalid/data/"),
          scope="data-",
        ) {
        Ok(g) => g.triples()
        Err(e) =>
          return error("parse-error", label + side + ": " + e.join("\n"))
      }
      if triples.any(t => {
          t.subject is @moonshacl.Blank(_) || t.object is @moonshacl.Blank(_)
        }) {
        return error(
          "request-error",
          label +
          "Text deltas support IRI subjects and IRI/literal objects; use the Graph API for blank-node updates",
        )
      }
      changes.push(triples)
    }
    draft.stage(changes[0], changes[1])
  }
  let preview = operation == "preview"
  let review = if preview { draft.preview() } else { draft.commit() }
  let update = review.inspection
  let response : Json = {
    "status": if preview {
      "previewed"
    } else {
      "updated"
    },
    "impact": update.impact_json(),
    "candidateRdf": update.candidate.to_ntriples(),
    "diagnostics": Json::array(plan.diagnostics().map(p => p.to_json())),
    "committed": update.committed,
    "before": review.before.to_json(),
    "diff": review.diff.to_json(),
    "stepCount": review.step_count,
    "canCommit": review.can_commit,
    "blocked": Json::array(review.blocked.map(b => b.to_json())),
    "report": update.report.to_json(),
    "graphRdf": session.graph().to_ntriples(),
    "graphTriples": session.graph().size(),
    "reportRdf": update.report.to_graph().to_ntriples(),
  }
  response.stringify()
}

///|
fn error(status : String, message : String) -> String {
  let json : Json = { "status": status, "message": message }
  json.stringify()
}
