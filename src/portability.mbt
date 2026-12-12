///|
/// An advisory about a portability boundary in a specific engine version.
/// Advisories never alter triples, affect strict mode or create violations.
pub(all) struct PortabilityNotice {
  code : String
  engine : String
  graph : String
  node : Term
  predicate : String
  message : String
}

///|
pub fn PortabilityNotice::to_json(self : PortabilityNotice) -> Json {
  {
    "code": self.code,
    "engine": self.engine,
    "graph": self.graph,
    "node": self.node.to_json(),
    "predicate": self.predicate,
    "message": self.message,
  }
}

///|
// Bound the walk even if a caller audits an uncompiled, cyclic RDF list.
fn mixed_case_ranges(shapes : Graph, head : Term) -> Bool {
  let seen : Map[Term, Bool] = Map([])
  let mut next = head
  while next != Iri(rdf + "nil") && !seen.contains(next) {
    seen[next] = true
    for value in shapes.objects(next, rdf + "first") {
      if value is Literal(text, _, _) && text != text.to_lower() {
        return true
      }
    }
    match shapes.objects(next, rdf + "rest") {
      [tail] => next = tail
      _ => break
    }
  }
  false
}

///|
/// Scan shapes and optional data for known portability hazards. This is a
/// conservative syntactic audit, not a prediction of a specific validation
/// outcome. One notice per (document, subject, predicate, code).
pub fn Graph::portability(
  self : Graph,
  data : Graph,
) -> Array[PortabilityNotice] {
  let js = "rdf-validate-shacl 0.6.5"
  let py = "pySHACL 0.30.1"
  let notices : Array[PortabilityNotice] = []
  let seen : Map[(String, Term, String, String), Bool] = Map([])
  let emit = fn(
    graph : String,
    t : Triple,
    code : String,
    engine : String,
    message : String,
  ) {
    let key = (graph, t.subject, t.predicate, code)
    if !seen.contains(key) {
      seen[key] = true
      notices.push({
        code,
        engine,
        graph,
        node: t.subject,
        predicate: t.predicate,
        message,
      })
    }
  }
  let numbers = fn(graph : String, t : Triple) {
    if t.object is Literal(text, datatype, None) {
      if (datatype == xsd + "decimal" || integer_datatype(datatype)) &&
        without_sign(text).replace_all(old=".", new="").length() > 15 {
        emit(
          graph, t, "numeric-precision", js, "More than 15 digits. Preserve exact integer or decimal order and check adjacent values without binary64 rounding.",
        )
      }
      if (datatype == xsd + "double" || datatype == xsd + "float") &&
        (text == "INF" || text == "-INF") {
        emit(
          graph, t, "infinite-bound", js, "Check XSD infinity against finite values. Do not substitute a finite sentinel in production.",
        )
      }
    }
  }
  let mut ordered = false
  let reader : Reader = { graph: self, reads: [], }
  let parameters : Map[Term, Bool] = Map([])
  for t in self.triples {
    if t.predicate.has_prefix(sh) {
      parameters[t.subject] = true
    }
  }
  for t in self.triples {
    let s = t.subject
    let p = t.predicate
    if p == sh + "qualifiedValueShape" &&
      self.objects(s, sh + "qualifiedMinCount").is_empty() &&
      self.objects(s, sh + "qualifiedMaxCount").is_empty() {
      emit(
        "shapes", t, "qualified-without-count", py, "A count-free sibling can still affect disjoint shapes. For a total sibling rule, test an explicit qualifiedMinCount of zero on a copy.",
      )
    }
    if p == sh + "uniqueLang" && t.object == Literal("1", xsd + "boolean", None) {
      emit(
        "shapes", t, "unique-lang-one", py, "Use true to activate uniqueLang or false to disable it explicitly. The RDF literal 1 is distinct from true.",
      )
    }
    if p == sh + "flags" &&
      t.object is Literal(flags, _, _) &&
      flags.contains("s") {
      emit(
        "shapes", t, "dot-all", py, "Check matches across line breaks. Test an explicit all-character class when the s flag is ignored.",
      )
    }
    if p == sh + "languageIn" && mixed_case_ranges(self, t.object) {
      emit(
        "shapes", t, "language-range-case", js, "Use lower-case language ranges. SPARQL language filtering is case insensitive.",
      )
    }
    if p == rdf + "type" &&
      t.object == Iri(rdfs + "Class") &&
      !is_instance(reader, s, Iri(sh + "NodeShape")) &&
      !is_instance(reader, s, Iri(sh + "PropertyShape")) &&
      !self.objects(s, sh + "targetClass").contains(s) &&
      parameters.contains(s) {
      emit(
        "shapes", t, "implicit-class", js, "Declare a NodeShape or PropertyShape explicitly if instances of this class should be targets. Otherwise keep the class and shape separate.",
      )
    }
    if p == sh + "minExclusive" ||
      p == sh + "maxExclusive" ||
      p == sh + "minInclusive" ||
      p == sh + "maxInclusive" ||
      p == sh + "lessThan" ||
      p == sh + "lessThanOrEquals" {
      ordered = true
      numbers("shapes", t)
    }
  }
  if ordered {
    for t in data.triples {
      numbers("data", t)
    }
  }
  notices
}
