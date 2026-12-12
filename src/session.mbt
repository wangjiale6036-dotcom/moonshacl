///|
priv struct CachedTask {
  reads : Array[Read]
  results : Array[ValidationResult]
}

///|
// Both maps belong to the same committed revision. Focus arrays are immutable
// after creation, including when shared by consecutive revisions.
struct Cached {
  entries : Map[(Term, Term), CachedTask]
  focuses : Map[Term, Array[Term]]
}

///|
fn Cached::empty() -> Cached {
  { entries: Map([]), focuses: Map([]), }
}

///|
// Core target enumeration has fewer dependencies than shape validation.
// Inspect the physical edit predicates (even RDF-equal replacements may
// change the spelling of a language literal used by targetObjectsOf).
fn target_affected(shape : Shape, edited : Map[String, Bool]) -> Bool {
  shape.targets.any(target => {
    match target {
      Node(_) => false
      Class(_) =>
        edited.contains(rdf + "type") || edited.contains(rdfs + "subClassOf")
      SubjectsOf(p) | ObjectsOf(p) => edited.contains(p)
    }
  })
}

///|
/// A session keeps validation state for one immutable compiled plan.
pub struct Session {
  priv plan : Plan
  priv mut graph : Graph
  priv mut cache : Cached
  priv mut revision : Int64
}

///|
pub(all) struct Update {
  committed : Bool
  report : Report
}

///|
fn copy_result(r : ValidationResult) -> ValidationResult {
  {
    ..r,
    path: r.path.map(copy_path),
    messages: r.messages.copy(),
    details: r.details.map(copy_result),
  }
}

///|
fn record_change(
  changes : Map[Read, Bool],
  triple : Triple,
) -> Unit raise ValidationFailure {
  // The session's compiled plan belongs to the initial rule set. Silently
  // changing graph references could make an accepted export fail to reload.
  if triple.predicate == sh + "shapesGraph" {
    raise ValidationFailure(
      "Cannot change sh:shapesGraph in a fixed-plan session. Resolve the candidate with load_shapes and recompile before starting a new session.",
    )
  }
  // Include absence reads as well as present values. A new or removed edge
  // invalidates each direction and any closed-shape read of its subject.
  changes[Objects(triple.subject, triple.predicate)] = true
  changes[Subjects(triple.predicate, triple.object)] = true
  changes[Outgoing(triple.subject)] = true
}

///|
fn cached_validate(
  plan : Plan,
  graph : Graph,
  cache : Cached,
  changes : Map[Read, Bool],
  edited : Map[String, Bool],
  retain_cache~ : Bool = true,
  trace~ : Trace? = None,
) -> (Report, Cached) raise ValidationFailure {
  let next = Cached::empty()
  let results = []
  let mut checked = 0
  let mut reused = 0
  for id in plan.shape_order {
    let shape = plan.shapes[id]
    let focuses = match cache.focuses.get(id) {
      Some(old) if !target_affected(shape, edited) => old
      _ => target_nodes(shape, graph)
    }
    if retain_cache {
      next.focuses[id] = focuses
    }
    for focus in focuses {
      let key = (id, focus)
      let previous = cache.entries.get(key)
      let (entry, from_cache) = match previous {
        Some(old) if !old.reads.any(r => changes.contains(r)) => {
          reused = reused + 1
          (old, true)
        }
        _ => {
          let reader : Reader = { graph, reads: [], }
          let results = evaluate_shape(plan, id, focus, reader)
          checked = checked + 1
          ({ reads: reader.reads, results, }, false)
        }
      }
      if retain_cache {
        next.entries[key] = entry
      }
      if trace is Some(t) {
        t.record(id, focus, previous, from_cache, changes)
      }
      // A preview discards its candidate cache. Newly evaluated results already
      // own their mutable paths/messages/details, so they can escape directly.
      // Reused results always require isolation from the live session cache.
      results.append(
        if retain_cache || from_cache {
          entry.results.map(copy_result)
        } else {
          entry.results
        },
      )
    }
  }
  if trace is Some(t) {
    for (key, _) in cache.entries {
      if !t.seen.contains(key) {
        t.tasks.push({ shape: key.0, focus: key.1, decision: LeftTarget, })
      }
    }
  }
  ({ conforms: results.is_empty(), results, checked, reused, }, next)
}

///|
/// The initial graph may be invalid; only conforming updates can be committed.
pub fn Session::new(
  plan : Plan,
  graph : Graph,
) -> Session raise ValidationFailure {
  // A caller can start a new session from Inspection.candidate. Materialize
  // once at this boundary so later previews never chain index overlays.
  let graph = match graph.base {
    Some(_) => Graph::from_unique(graph.triples)
    None => graph
  }
  let (_, cache) = cached_validate(
    plan,
    graph,
    Cached::empty(),
    Map([]),
    Map([]),
  )
  { plan, graph, cache, revision: 0L, }
}

///|
fn Session::install(self : Session, graph : Graph, cache : Cached) -> Unit {
  self.graph = graph
  self.cache = cache
  self.revision = self.revision + 1L
}

///|
pub fn Session::graph(self : Session) -> Graph {
  self.graph
}

///|
pub fn Session::report(self : Session) -> Report raise ValidationFailure {
  let (report, _) = cached_validate(
    self.plan,
    self.graph,
    self.cache,
    Map([]),
    Map([]),
    retain_cache=false,
  )
  report
}

///|
fn Session::candidate(
  self : Session,
  additions : Array[Triple],
  removals : Array[Triple],
  retain_cache~ : Bool = true,
  trace~ : Trace? = None,
) -> (Graph, Report, Cached) raise ValidationFailure {
  let edited : Map[String, Bool] = Map([])
  let removed : Map[Triple, Bool] = Map([])
  let added : Map[Triple, Bool] = Map([])
  for t in removals {
    removed[t] = true
    edited[t.predicate] = true
  }
  for t in additions {
    added[t] = false
    edited[t.predicate] = true
  }
  let triples = []
  let changes : Map[Read, Bool] = Map([])
  for t in self.graph.triples {
    if !removed.contains(t) {
      triples.push(t)
    } else if !added.contains(t) {
      record_change(changes, t)
      if trace is Some(log) {
        log.removals.push(t)
      }
    }
  }
  // Retained triples are already unique. Visit additions in input order,
  // keeping their first representative only when not retained from the old
  // graph. This proves uniqueness without hashing every retained triple again.
  // The map uses the same RDF equality as Graph::new, including language case.
  let retained = triples.length()
  for t in additions {
    if added[t] {
      continue
    }
    added[t] = true
    let existed = self.graph.spo
      .get_or_default((t.subject, t.predicate), [])
      .contains(t.object)
    if !existed {
      record_change(changes, t)
      if trace is Some(log) {
        log.additions.push(t)
      }
    }
    if !existed || removed.contains(t) {
      triples.push(t)
    }
  }
  let graph = if retain_cache {
    Graph::from_unique(triples)
  } else {
    self.graph.preview_index(triples, retained, removed)
  }
  let (report, cache) = cached_validate(
    self.plan,
    graph,
    self.cache,
    changes,
    edited,
    retain_cache~,
    trace~,
  )
  (graph, report, cache)
}

///|
/// Inspect a proposed graph without changing graph or cache, including on success.
pub fn Session::preview(
  self : Session,
  additions : Array[Triple],
  removals : Array[Triple],
) -> Report raise ValidationFailure {
  let (_, report, _) = self.candidate(additions, removals, retain_cache=false)
  report
}

///|
/// Deletes are applied before additions. A rejected update changes neither graph nor cache.
pub fn Session::apply(
  self : Session,
  additions : Array[Triple],
  removals : Array[Triple],
) -> Update raise ValidationFailure {
  let (graph, report, cache) = self.candidate(additions, removals)
  let committed = report.conforms
  if committed {
    self.install(graph, cache)
  }
  { committed, report, }
}
