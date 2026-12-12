///|
/// A reason for running or skipping one (root shape, focus) validation task.
/// Dependencies are reads that changed since the last committed graph.
/// They explain cache invalidation, not necessarily the cause of a violation.
#derive(Eq, @debug.Debug)
pub(all) enum Decision {
  EnteredTarget
  LeftTarget
  Rechecked(Array[Read])
  Reused
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct TaskImpact {
  shape : Term
  focus : Term
  decision : Decision
}

///|
/// The proposed graph and net RDF changes, even for rejected proposals.
/// The authoritative saved graph always comes from Session::graph.
pub(all) struct Inspection {
  committed : Bool
  candidate : Graph
  report : Report
  additions : Array[Triple]
  removals : Array[Triple]
  tasks : Array[TaskImpact]
}

///|
priv struct Trace {
  seen : Map[(Term, Term), Bool]
  tasks : Array[TaskImpact]
  additions : Array[Triple]
  removals : Array[Triple]
}

///|
fn Trace::record(
  self : Trace,
  shape : Term,
  focus : Term,
  previous : CachedTask?,
  reused : Bool,
  changed : Map[Read, Bool],
) -> Unit {
  self.seen[(shape, focus)] = true
  let decision = match previous {
    None => EnteredTarget
    Some(_) if reused => Reused
    Some(entry) => {
      // A read repeated along multiple paths is still one dependency.
      let seen : Map[Read, Bool] = Map([])
      let hits = []
      for read in entry.reads {
        if changed.contains(read) && !seen.contains(read) {
          hits.push(read)
          seen[read] = true
        }
      }
      Rechecked(hits)
    }
  }
  self.tasks.push({ shape, focus, decision, })
}

///|
/// Trace the exact validation pass used for the decision. The regular preview
/// and apply paths avoid allocating trace arrays. A trace never owns live cache
/// arrays, even when a caller clears the returned results and dependencies.
fn Session::inspect_candidate(
  self : Session,
  additions : Array[Triple],
  removals : Array[Triple],
  commit~ : Bool,
  policy? : Draft,
) -> (Inspection, Array[BlockReason]) raise ValidationFailure {
  let trace : Trace = { seen: Map([]), tasks: [], additions: [], removals: [], }
  let (candidate, report, cache) = self.candidate(
    additions,
    removals,
    retain_cache=commit,
    trace=Some(trace),
  )
  let blocked = match policy {
    Some(draft) => draft.check_policy(candidate, trace.tasks)
    None => []
  }
  let committed = commit && report.conforms && blocked.is_empty()
  if committed {
    self.install(candidate, cache)
  }
  (
    {
      committed,
      candidate,
      report,
      additions: trace.additions,
      removals: trace.removals,
      tasks: trace.tasks,
    },
    blocked,
  )
}

///|
/// Explain a proposal without changing saved graph or validation cache.
pub fn Session::explain(
  self : Session,
  additions : Array[Triple],
  removals : Array[Triple],
) -> Inspection raise ValidationFailure {
  self.inspect_candidate(additions, removals, commit=false).0
}

///|
/// Validate and explain in one pass, committing only a conforming proposal.
pub fn Session::apply_explained(
  self : Session,
  additions : Array[Triple],
  removals : Array[Triple],
) -> Inspection raise ValidationFailure {
  self.inspect_candidate(additions, removals, commit=true).0
}

///|
pub fn Read::to_json(self : Read) -> Json {
  match self {
    Objects(subject, predicate) =>
      {
        "read": "objects",
        "subject": subject.to_json(),
        "predicate": predicate,
      }
    Subjects(predicate, object) =>
      { "read": "subjects", "predicate": predicate, "object": object.to_json() }
    Outgoing(subject) => { "read": "outgoing", "subject": subject.to_json() }
  }
}

///|
pub fn TaskImpact::to_json(self : TaskImpact) -> Json {
  let (action, hits) = match self.decision {
    EnteredTarget => ("entered", [])
    LeftTarget => ("left", [])
    Reused => ("reused", [])
    Rechecked(reads) => ("rechecked", reads)
  }
  {
    "rootShape": self.shape.to_json(),
    "focusNode": self.focus.to_json(),
    "decision": action,
    "changedReads": Json::array(hits.map(read => read.to_json())),
  }
}

///|
pub fn Triple::to_json(self : Triple) -> Json {
  {
    "subject": self.subject.to_json(),
    "predicate": self.predicate,
    "object": self.object.to_json(),
  }
}

///|
pub fn Inspection::impact_json(self : Inspection) -> Json {
  {
    "additions": Json::array(self.additions.map(t => t.to_json())),
    "removals": Json::array(self.removals.map(t => t.to_json())),
    "tasks": Json::array(self.tasks.map(t => t.to_json())),
  }
}
