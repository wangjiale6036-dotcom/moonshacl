///|
/// A term's identity includes its lexical spelling and datatype, never its coerced value.
#derive(@debug.Debug)
pub(all) enum Term {
  Iri(String)
  Blank(String)
  Literal(String, String, String?)
}

///|
pub impl Eq for Term with fn equal(self, other) {
  match (self, other) {
    (Iri(a), Iri(b)) | (Blank(a), Blank(b)) => a == b
    (Literal(a, ad, al), Literal(b, bd, bl)) =>
      a == b &&
      ad == bd &&
      al.map(s => s.to_lower()) == bl.map(s => s.to_lower())
    _ => false
  }
}

///|
pub impl Hash for Term with fn hash_combine(self, hasher) {
  match self {
    Iri(s) => {
      hasher.combine_int(0)
      hasher.combine_string(s)
    }
    Blank(s) => {
      hasher.combine_int(1)
      hasher.combine_string(s)
    }
    Literal(value, datatype, language) => {
      hasher.combine_int(2)
      hasher.combine_string(value)
      hasher.combine_string(datatype)
      match language {
        Some(tag) => {
          hasher.combine_int(1)
          hasher.combine_string(tag.to_lower())
        }
        None => hasher.combine_int(0)
      }
    }
  }
}

///|
pub extend Term with Eq::{equal, not_equal}

///|
pub extend Term with Hash::{hash, hash_combine}

///|
pub extend Term with @debug.Debug::{to_repr}

///|
#derive(Eq, Hash, @debug.Debug)
pub(all) struct Triple {
  subject : Term
  predicate : String
  object : Term
}

///|
pub extend Triple with Eq::{equal, not_equal}

///|
pub extend Triple with Hash::{hash, hash_combine}

///|
pub extend Triple with @debug.Debug::{to_repr}

///|
/// Graphs use RDF set semantics: duplicate triples never count twice.
pub struct Graph {
  priv triples : Array[Triple]
  priv spo : Map[(Term, String), Array[Term]]
  priv pos : Map[(String, Term), Array[Term]]
  // Preview graphs shadow complete index buckets of a single immutable base.
  // An empty bucket hides all former values. Missing buckets read the base.
  priv base : Graph?
}

///|
pub fn Graph::new(triples : Array[Triple]) -> Graph {
  let result : Array[Triple] = []
  let seen : Map[Triple, Bool] = Map([])
  let spo : Map[(Term, String), Array[Term]] = Map([])
  let pos : Map[(String, Term), Array[Term]] = Map([])
  for t in triples {
    if !seen.contains(t) {
      seen[t] = true
      result.push(t)
      spo.get_or_init((t.subject, t.predicate), () => []).push(t.object)
      pos.get_or_init((t.predicate, t.object), () => []).push(t.subject)
    }
  }
  { triples: result, spo, pos, base: None, }
}

///|
// Internal constructor for an owned array already proved RDF-distinct by the
// session delta builder. Public Graph::new must still deduplicate arbitrary input.
fn Graph::from_unique(triples : Array[Triple]) -> Graph {
  let spo : Map[(Term, String), Array[Term]] = Map([])
  let pos : Map[(String, Term), Array[Term]] = Map([])
  for t in triples {
    spo.get_or_init((t.subject, t.predicate), () => []).push(t.object)
    pos.get_or_init((t.predicate, t.object), () => []).push(t.subject)
  }
  { triples, spo, pos, base: None, }
}

///|
// Only final additions appear after 'retained'. Filter each affected bucket
// once even for a batch touching many objects of a single subject. A physical
// removal + re-addition must still move that term to the end of both indexes.
fn Graph::preview_index(
  self : Graph,
  triples : Array[Triple],
  retained : Int32,
  removed : Map[Triple, Bool],
) -> Graph {
  let spo : Map[(Term, String), Array[Term]] = Map([])
  let pos : Map[(String, Term), Array[Term]] = Map([])
  for (t, _) in removed {
    let s = t.subject
    let p = t.predicate
    let o = t.object
    spo.get_or_init((s, p), () => {
      self.spo
      .get_or_default((s, p), [])
      .filter(node => {
        !removed.contains({ subject: s, predicate: p, object: node, })
      })
    })
    |> ignore
    pos.get_or_init((p, o), () => {
      self.pos
      .get_or_default((p, o), [])
      .filter(node => {
        !removed.contains({ subject: node, predicate: p, object: o, })
      })
    })
    |> ignore
  }
  for i in retained..<triples.length() {
    let t = triples[i]
    let s = t.subject
    let p = t.predicate
    let o = t.object
    spo.get_or_init((s, p), () => self.objects(s, p)).push(o)
    pos.get_or_init((p, o), () => self.subjects(p, o)).push(s)
  }
  { triples, spo, pos, base: Some(self), }
}

///|
pub fn Graph::triples(self : Graph) -> Array[Triple] {
  self.triples.copy()
}

///|
pub fn Graph::size(self : Graph) -> Int32 {
  self.triples.length()
}

///|
pub let rdf : String = "http://www.w3.org/1999/02/22-rdf-syntax-ns#"

///|
pub let rdfs : String = "http://www.w3.org/2000/01/rdf-schema#"

///|
pub let sh : String = "http://www.w3.org/ns/shacl#"

///|
pub let xsd : String = "http://www.w3.org/2001/XMLSchema#"

///|
pub fn literal(value : String) -> Term {
  Literal(value, xsd + "string", None)
}

///|
pub fn lang_literal(value : String, language : String) -> Term {
  Literal(value, rdf + "langString", Some(language.to_lower()))
}

///|
pub fn Graph::objects(
  self : Graph,
  subject : Term,
  predicate : String,
) -> Array[Term] {
  match self.spo.get((subject, predicate)) {
    Some(values) => values.copy()
    None =>
      match self.base {
        Some(parent) =>
          parent.spo.get_or_default((subject, predicate), []).copy()
        None => []
      }
  }
}

///|
pub fn Graph::subjects(
  self : Graph,
  predicate : String,
  object : Term,
) -> Array[Term] {
  match self.pos.get((predicate, object)) {
    Some(values) => values.copy()
    None =>
      match self.base {
        Some(parent) =>
          parent.pos.get_or_default((predicate, object), []).copy()
        None => []
      }
  }
}

///|
pub fn Term::to_ntriples(self : Term) -> String {
  match self {
    Iri(s) => "<" + s + ">"
    Blank(s) => "_:" + s
    Literal(value, datatype, language) => {
      let quoted = Json::string(value).stringify()
      match language {
        Some(tag) => quoted + "@" + tag
        None => quoted + "^^<" + datatype + ">"
      }
    }
  }
}

///|
#derive(Eq, Hash, @debug.Debug)
pub(all) enum Path {
  Predicate(String)
  Inverse(Path)
  Sequence(Array[Path])
  Alternative(Array[Path])
  ZeroOrMore(Path)
  OneOrMore(Path)
  ZeroOrOne(Path)
}

///|
pub extend Path with Eq::{equal, not_equal}

///|
pub extend Path with @debug.Debug::{to_repr}

///|
/// Shape compilation errors are not validation results.
#derive(Eq, @debug.Debug)
pub(all) struct Problem {
  node : Term
  predicate : String
  message : String
}

///|
pub extend Problem with Eq::{equal, not_equal}

///|
pub extend Problem with @debug.Debug::{to_repr}

///|
#derive(Eq, @debug.Debug)
pub(all) struct ValidationResult {
  focus_node : Term
  source_shape : Term
  component : String
  severity : Term
  path : Path?
  value : Term?
  messages : Array[Term]
  details : Array[ValidationResult]
}

///|
pub extend ValidationResult with Eq::{equal, not_equal}

///|
pub extend ValidationResult with @debug.Debug::{to_repr}

///|
pub(all) struct Report {
  conforms : Bool
  results : Array[ValidationResult]
  checked : Int32
  reused : Int32
}

///|
/// An execution failure is distinct from a non-conforming validation report.
pub(all) suberror ValidationFailure {
  ValidationFailure(String)
}

///|
/// Read dependencies include absence queries, preventing stale minCount/closed results.
#derive(Eq, Hash, @debug.Debug)
pub(all) enum Read {
  Objects(Term, String)
  Subjects(String, Term)
  Outgoing(Term)
}

///|
priv struct Reader {
  graph : Graph
  reads : Array[Read]
}

///|
fn Reader::objects(self : Reader, s : Term, p : String) -> Array[Term] {
  self.reads.push(Objects(s, p))
  self.graph.objects(s, p)
}

///|
fn Reader::subjects(self : Reader, p : String, o : Term) -> Array[Term] {
  self.reads.push(Subjects(p, o))
  self.graph.subjects(p, o)
}

///|
fn Reader::outgoing(self : Reader, s : Term) -> Array[Triple] {
  self.reads.push(Outgoing(s))
  self.graph.triples.filter(t => t.subject == s)
}

///|
fn unique(nodes : Array[Term]) -> Array[Term] {
  let seen : Map[Term, Bool] = Map([])
  let out = []
  for node in nodes {
    if !seen.contains(node) {
      seen[node] = true
      out.push(node)
    }
  }
  out
}
