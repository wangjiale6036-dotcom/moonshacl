///|
fn finding(focus : Term) -> ValidationResult {
  {
    focus_node: focus,
    source_shape: Iri("urn:S"),
    component: sh + "MinCountConstraintComponent",
    severity: Iri(sh + "Violation"),
    value: None,
    path: Some(Sequence([Predicate("urn:a"), Inverse(Predicate("urn:b"))])),
    messages: [lang_literal("name", "en"), literal("x")],
    details: [],
  }
}

///|
fn finding_report(results : Array[ValidationResult]) -> Report {
  { conforms: results.is_empty(), results, checked: 1, reused: 0, }
}

///|
test "report difference matches repeated findings, nested result bags and term identity" {
  let a = finding(Iri("urn:a"))
  let b = finding(Iri("urn:b"))
  let c = finding(Iri("urn:c"))
  let nested = { ..a, details: [a, b], }
  let other = {
    ..a,
    details: [b, a],
    messages: [literal("x"), Literal("name", rdf + "langString", Some("EN"))],
  }
  let d = finding_report([nested, a, a, b]).diff(
    finding_report([c, other, a, c]),
  )
  assert_eq(d.resolved, [a, b])
  assert_eq(d.added, [c, c])
  assert_eq(d.persistent, [other, a])
  d.persistent[0].messages.clear()
  d.persistent[0].details[0].messages.clear()
  assert_eq(other.messages.length(), 2)
  assert_eq(b.messages.length(), 2)
  assert_eq(d.resolved[1].messages.length(), 2)
}

///|
test "structural differences are not collapsed into count differences" {
  let a = finding(Iri("urn:x"))
  for
    item in [
      { ..a, component: "urn:other", },
      { ..a, severity: Iri(sh + "Info"), },
      {
        ..a,
        path: Some(Sequence([Inverse(Predicate("urn:b")), Predicate("urn:a")])),
      },
      { ..a, source_shape: Iri("urn:T"), },
      { ..a, value: Some(literal("x")), },
      { ..a, messages: [], },
      { ..a, details: [a], },
    ] {
    let d = finding_report([a]).diff(finding_report([item]))
    assert_eq(d.resolved, [a])
    assert_eq(d.added, [item])
    assert_true(d.persistent.is_empty())
  }
}

///|
test "matching blank labels across documents must be explicitly scoped" {
  let a = finding(Iri("urn:x"))
  let parent = { ..a, details: [finding(Blank("nested"))], }
  let left = finding_report([parent, a])
  let right = finding_report([a, parent])
  let d = left.diff(right)
  assert_eq(d.uncertain_before, [parent])
  assert_eq(d.uncertain_after, [parent])
  assert_eq(d.persistent, [a])
  assert_true(d.added.is_empty() && d.resolved.is_empty())
  assert_eq(left.diff(right, same_scope=true).persistent, [a, parent])
}
