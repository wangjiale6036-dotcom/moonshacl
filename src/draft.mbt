///|
/// Business policy is independent of the W3C conformance report.
#derive(Eq, @debug.Debug)
pub(all) enum BlockReason {
  EmptyGraph
  TargetLost(Term, Term)
  RequiredTargetMissing(Term, Term)
}

///|
pub extend BlockReason with Eq::{equal, not_equal}

///|
pub extend BlockReason with @debug.Debug::{to_repr}

///|
pub fn BlockReason::to_json(self : BlockReason) -> Json {
  match self {
    EmptyGraph => { "code": "empty-graph" }
    TargetLost(shape, focus) =>
      {
        "code": "target-lost",
        "rootShape": shape.to_json(),
        "focusNode": focus.to_json(),
      }
    RequiredTargetMissing(shape, focus) =>
      {
        "code": "missing-required-target",
        "rootShape": shape.to_json(),
        "focusNode": focus.to_json(),
      }
  }
}

///|
/// A snapshot of one review. Changing its arrays cannot change the draft.
pub(all) struct Review {
  inspection : Inspection
  before : Report
  diff : ReportDiff
  blocked : Array[BlockReason]
  can_commit : Bool
  step_count : Int32
}

///|
/// Ordered edits relative to a particular revision of a Session. No candidate
/// graph or cache is retained between reviews. A stale draft cannot overwrite
/// another writer. This is an in-process guard, not cross-process locking.
pub struct Draft {
  priv owner : Session
  priv revision : Int64
  priv mut closed : Bool
  priv steps : Array[(Array[Triple], Array[Triple])]
  priv protect_targets : Bool
  priv nonempty : Bool
  priv required : Array[(Term, Term)]
}

///|
/// A guarded draft blocks target loss and empty candidates. Explicit pairs
/// also cover targets that were never present in the starting graph.
pub fn Session::guarded_draft(
  self : Session,
  required_targets~ : Array[(Term, Term)] = [],
) -> Draft {
  self.draft(protect_targets=true, nonempty=true, required_targets~)
}

///|
/// Required pairs are (root shape, focus node). Unlike protect_targets, an
/// explicit requirement also catches a target missing from the original graph.
pub fn Session::draft(
  self : Session,
  protect_targets~ : Bool = false,
  nonempty~ : Bool = false,
  required_targets~ : Array[(Term, Term)] = [],
) -> Draft {
  {
    owner: self,
    revision: self.revision,
    closed: false,
    steps: [],
    protect_targets,
    nonempty,
    required: required_targets.copy(),
  }
}

///|
fn Draft::check_policy(
  self : Draft,
  graph : Graph,
  tasks : Array[TaskImpact],
) -> Array[BlockReason] {
  let blocked = []
  if self.nonempty && graph.size() == 0 {
    blocked.push(EmptyGraph)
  }
  if self.protect_targets {
    for task in tasks {
      if task.decision is LeftTarget {
        blocked.push(TargetLost(task.shape, task.focus))
      }
    }
  }
  if !self.required.is_empty() {
    let seen : Map[(Term, Term), Bool] = Map([])
    for t in tasks {
      if !(t.decision is LeftTarget) {
        seen[(t.shape, t.focus)] = true
      }
    }
    for key in self.required {
      if !seen.contains(key) {
        blocked.push(RequiredTargetMissing(key.0, key.1))
        seen[key] = true
      }
    }
  }
  blocked
}

///|
fn Draft::ensure_open(self : Draft) -> Unit raise ValidationFailure {
  if self.closed {
    raise ValidationFailure("Draft already committed or discarded")
  }
  if self.owner.revision != self.revision {
    raise ValidationFailure(
      "Stale draft: the session advanced. Restart from the saved graph.",
    )
  }
}

///|
/// Append a step. Within a step remove first, then add. Constraints and policy
/// are checked on the combined candidate by preview and commit.
pub fn Draft::stage(
  self : Draft,
  additions : Array[Triple],
  removals : Array[Triple],
) -> Unit raise ValidationFailure {
  self.ensure_open()
  self.steps.push((additions.copy(), removals.copy()))
}

///|
pub fn Draft::step_count(self : Draft) -> Int32 {
  self.steps.length()
}

///|
/// Undo the last step. Returns false if no step remains to undo.
pub fn Draft::undo(self : Draft) -> Bool raise ValidationFailure {
  self.ensure_open()
  self.steps.pop() is Some(_)
}

///|
/// Permanently discard this draft, including stale drafts.
pub fn Draft::discard(self : Draft) -> Unit {
  self.steps.clear()
  self.closed = true
}

///|
/// Collapse edits to one ordered patch without constructing intermediate
/// graphs. Keep the first spelling of each uninterrupted run of additions.
/// Removing then re-adding even an original triple moves it to the end.
fn Draft::patch(self : Draft) -> (Array[Triple], Array[Triple]) {
  let removed : Map[Triple, Bool] = Map([])
  let active : Map[Triple, Int32] = Map([])
  let additions = []
  let removals = []
  for (add, remove) in self.steps {
    for t in remove {
      if !removed.contains(t) {
        removed[t] = true
        removals.push(t)
      }
      active.remove(t)
    }
    for t in add {
      if !active.contains(t) {
        active[t] = additions.length()
        additions.push(t)
      }
    }
  }
  let ordered = []
  for i, t in additions {
    if active.get(t) == Some(i) {
      ordered.push(t)
    }
  }
  (ordered, removals)
}

///|
fn Draft::review(
  self : Draft,
  commit~ : Bool,
) -> Review raise ValidationFailure {
  self.ensure_open()
  let step_count = self.step_count()
  let (add, remove) = self.patch()
  let before = self.owner.report()
  let (inspection, blocked) = self.owner.inspect_candidate(
    add,
    remove,
    commit~,
    policy=self,
  )
  if inspection.committed {
    self.discard()
  }
  {
    inspection,
    blocked,
    step_count,
    before,
    can_commit: inspection.report.conforms && blocked.is_empty(),
    diff: before.diff(inspection.report, same_scope=true),
  }
}

///|
/// Always leave the saved graph, cache and revision unchanged.
pub fn Draft::preview(self : Draft) -> Review raise ValidationFailure {
  self.review(commit=false)
}

///|
/// Revalidate all staged changes as one proposal. Refusals leave the draft
/// editable. Success installs the candidate and its cache and closes the draft.
pub fn Draft::commit(self : Draft) -> Review raise ValidationFailure {
  self.review(commit=true)
}
