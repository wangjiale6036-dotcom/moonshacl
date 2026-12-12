///|
/// A multiset comparison. Ambiguous results contain blank nodes from
/// independently loaded documents. They are not counted as fixes or regressions.
pub(all) struct ReportDiff {
  resolved : Array[ValidationResult]
  persistent : Array[ValidationResult]
  added : Array[ValidationResult]
  uncertain_before : Array[ValidationResult]
  uncertain_after : Array[ValidationResult]
}

///|
#derive(Eq, Hash)
priv struct FindingKey {
  focus : Term
  shape : Term
  path : Path?
  component : String
  severity : Term
  value : Term?
  messages : Array[Int32]
  details : Array[Int32]
}

///|
priv struct Comparison {
  shared : Bool
  messages : Map[Term, Int32]
  findings : Map[FindingKey, Int32]
}

///|
/// Intern equal subtrees in a common dictionary. List order is significant for
/// paths, but messages and details are multisets. Hash collisions use full Eq.
fn Comparison::key(self : Comparison, r : ValidationResult) -> Int32? {
  if !self.shared &&
    (
      r.focus_node is Blank(_) ||
      r.source_shape is Blank(_) ||
      r.severity is Blank(_) ||
      r.value is Some(Blank(_))
    ) {
    return None
  }
  let details = []
  for child in r.details {
    match self.key(child) {
      Some(id) => details.push(id)
      None => return None
    }
  }
  let messages = []
  for message in r.messages {
    if !self.shared && message is Blank(_) {
      return None
    }
    messages.push(
      self.messages.get_or_init(message, () => self.messages.length()),
    )
  }
  messages.sort()
  details.sort()
  let key : FindingKey = {
    focus: r.focus_node,
    shape: r.source_shape,
    path: r.path,
    component: r.component,
    severity: r.severity,
    value: r.value,
    messages,
    details,
  }
  Some(self.findings.get_or_init(key, () => self.findings.length()))
}

///|
/// Compare this report to a later report. Enable same_scope only for the same
/// shape and data blank-node identities, e.g. a single Session. Preserve report
/// order, repeated findings and ownership of paths, messages and nested results.
pub fn Report::diff(
  self : Report,
  after : Report,
  same_scope~ : Bool = false,
) -> ReportDiff {
  let comp : Comparison = {
    shared: same_scope,
    messages: Map([]),
    findings: Map([]),
  }
  let diff : ReportDiff = {
    resolved: [],
    persistent: [],
    added: [],
    uncertain_before: [],
    uncertain_after: [],
  }
  let available : Map[Int32, Int32] = Map([])
  let keys = self.results.map(r => comp.key(r))
  for key in keys {
    if key is Some(id) {
      available[id] = available.get_or_default(id, 0) + 1
    }
  }
  for r in after.results {
    match comp.key(r) {
      None => diff.uncertain_after.push(copy_result(r))
      Some(id) => {
        let count = available.get_or_default(id, 0)
        if count > 0 {
          available[id] = count - 1
          diff.persistent.push(copy_result(r))
        } else {
          diff.added.push(copy_result(r))
        }
      }
    }
  }
  for index, key in keys {
    match key {
      None => diff.uncertain_before.push(copy_result(self.results[index]))
      Some(id) if available[id] > 0 => {
        available[id] = available[id] - 1
        diff.resolved.push(copy_result(self.results[index]))
      }
      _ => ()
    }
  }
  diff
}

///|
pub fn ReportDiff::to_json(self : ReportDiff) -> Json {
  let rows = fn(rs : Array[ValidationResult]) {
    Json::array(rs.map(r => r.to_json()))
  }
  {
    "resolved": rows(self.resolved),
    "persistent": rows(self.persistent),
    "added": rows(self.added),
    "uncertainBefore": rows(self.uncertain_before),
    "uncertainAfter": rows(self.uncertain_after),
  }
}
