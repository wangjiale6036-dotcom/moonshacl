///|
// Use exact document order, blank labels, lexical forms and policy. Never
// accept a stored report or dependency list as a substitute for evaluation.
fn Draft::checkpoint_base(self : Draft) -> Json {
  let plan = self.owner.plan
  {
    "shapes": Json::array(plan.source_triples.map(t => t.to_json())),
    "data": Json::array(self.owner.graph.triples.map(t => t.to_json())),
    "timezone": match plan.implicit_timezone {
      Some(minutes) => Json::number(minutes.to_double())
      None => Json::null()
    },
    "protectTargets": self.protect_targets,
    "nonempty": self.nonempty,
    "required": Json::array(
      self.required.map(pair => {
        Json::array([pair.0.to_json(), pair.1.to_json()])
      }),
    ),
  }
}

///|
/// Serialize trusted, in-process Graph edits. The caller owns durable storage.
/// Contains the full data, shapes and steps. Do not publish private checkpoints.
pub fn Draft::checkpoint(self : Draft) -> String raise ValidationFailure {
  self.ensure_open()
  let steps = self.steps.map(pair => {
    Json::array([
      Json::array(pair.0.map(t => t.to_json())),
      Json::array(pair.1.map(t => t.to_json())),
    ])
  })
  let value : Json = {
    "format": "MoonSHACL-GraphDraft/1",
    "base": self.checkpoint_base(),
    "steps": Json::array(steps),
  }
  value.stringify()
}

///|
fn checkpoint_term(value : Json) -> Term raise ValidationFailure {
  guard value is Object(node) else {
    raise ValidationFailure("Expected checkpoint RDF term")
  }
  let term : Term = match (node.get("termType"), node.get("value")) {
    (Some(String("NamedNode")), Some(String(s))) => Iri(s)
    (Some(String("BlankNode")), Some(String(s))) => Blank(s)
    (Some(String("Literal")), Some(String(s))) =>
      match (node.get("datatype"), node.get("language")) {
        (Some(String(d)), Some(Null)) => Literal(s, d, None)
        (Some(String(d)), Some(String(tag))) => Literal(s, d, Some(tag))
        _ => raise ValidationFailure("Invalid checkpoint literal")
      }
    _ => raise ValidationFailure("Invalid checkpoint RDF term")
  }
  if term.to_json() != value {
    raise ValidationFailure("Unexpected checkpoint term fields")
  }
  term
}

///|
fn checkpoint_edges(value : Json) -> Array[Triple] raise ValidationFailure {
  guard value is Array(items) else {
    raise ValidationFailure("Expected checkpoint triple array")
  }
  let result = []
  for item in items {
    guard item is Object(t) else {
      raise ValidationFailure("Expected checkpoint triple")
    }
    match (t.get("subject"), t.get("predicate"), t.get("object")) {
      (Some(s), Some(String(p)), Some(o)) if t.length() == 3 => {
        let subject = checkpoint_term(s)
        if subject is Literal(_, _, _) {
          raise ValidationFailure("Checkpoint RDF subject cannot be a literal")
        }
        result.push({ subject, predicate: p, object: checkpoint_term(o), })
      }
      _ => raise ValidationFailure("Unexpected checkpoint triple fields")
    }
  }
  result
}

///|
/// Restore a trusted Graph API checkpoint to an empty draft with the same
/// rules, ordered base graph and policy. Evaluate in isolation first. A
/// nonconforming draft remains editable. Errors never replace live edits.
pub fn Draft::restore(
  self : Draft,
  text : String,
) -> Review raise ValidationFailure {
  self.ensure_open()
  if !self.steps.is_empty() {
    raise ValidationFailure("Restore requires an empty draft")
  }
  let value = @json.parse(text) catch {
    _ => raise ValidationFailure("Invalid draft checkpoint JSON")
  }
  guard value is Object(obj) else {
    raise ValidationFailure("Expected checkpoint object")
  }
  if obj.length() != 3 ||
    obj.get("format") != Some(Json::string("MoonSHACL-GraphDraft/1")) {
    raise ValidationFailure("Unsupported draft checkpoint format")
  }
  if obj.get("base") != Some(self.checkpoint_base()) {
    raise ValidationFailure(
      "Draft checkpoint does not match shapes, graph, timezone or policy",
    )
  }
  guard obj.get("steps") is Some(Array(steps)) else {
    raise ValidationFailure("Missing checkpoint steps")
  }
  let isolated = self.owner.draft(
    protect_targets=self.protect_targets,
    nonempty=self.nonempty,
    required_targets=self.required,
  )
  for step in steps {
    guard step is Array([add, remove]) else {
      raise ValidationFailure("Invalid checkpoint step")
    }
    isolated.stage(checkpoint_edges(add), checkpoint_edges(remove))
  }
  let review = isolated.preview()
  self.steps.append(isolated.steps)
  review
}
