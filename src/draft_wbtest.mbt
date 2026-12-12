///|
fn draft_session() -> Session raise ValidationFailure {
  let shape = Iri("urn:Required")
  let property = Iri("urn:nameRule")
  let plan = compile(
    Graph::new([
      impact_edge(shape, sh + "targetClass", Iri("urn:Person")),
      impact_edge(shape, sh + "property", property),
      impact_edge(property, sh + "path", Iri("urn:name")),
      impact_edge(
        property,
        sh + "minCount",
        Literal("1", xsd + "integer", None),
      ),
    ]),
  ).unwrap()
  Session::new(plan, Graph::new([membership("a"), membership("b")]))
}

///|
fn membership(id : String) -> Triple {
  impact_edge(Iri("urn:" + id), rdf + "type", Iri("urn:Person"))
}

///|
fn named(id : String) -> Triple {
  impact_edge(Iri("urn:" + id), "urn:name", literal(id))
}

///|
test "multi-edit repair keeps rejected steps, supports undo and commits once" {
  let s = draft_session()
  let original = s.graph().triples()
  let d = s.draft()
  assert_false(d.undo())
  let input = [named("a")]
  d.stage(input, [])
  input.clear()
  let refused = d.commit()
  assert_false(refused.can_commit || refused.inspection.committed)
  assert_eq(refused.diff.resolved.length(), 1)
  assert_eq(refused.diff.persistent.length(), 1)
  assert_eq(d.step_count(), 1)
  d.stage([named("b")], [named("a")])
  let preview = d.preview()
  assert_eq(preview.inspection.report.results[0].focus_node, Iri("urn:a"))
  assert_true(d.undo())
  d.stage([named("b")], [])
  let fixed = d.preview()
  assert_true(fixed.can_commit)
  assert_eq(fixed.step_count, 2)
  assert_eq(fixed.diff.resolved.length(), 2)
  fixed.inspection.additions.clear()
  assert_eq(s.graph().triples(), original)
  assert_eq(s.report().results.length(), 2)
  let saved = d.commit()
  assert_true(saved.inspection.committed)
  assert_eq(saved.step_count, 2)
  assert_eq(s.graph().triples(), fixed.inspection.candidate.triples())
  assert_eq(s.report().reused, 2)
  assert_true(s.report().conforms)
  let mut closed = false
  ignore(d.commit()) catch {
    ValidationFailure(_) => closed = true
  }
  assert_true(closed)
}

///|
test "policy refusal is independent of Core and leaves saved state and cache untouched" {
  let s = draft_session()
  let d = s.draft(protect_targets=true, nonempty=true)
  d.stage([], s.graph().triples())
  let denied = d.commit()
  assert_true(denied.inspection.report.conforms)
  assert_false(denied.inspection.committed || denied.can_commit)
  assert_eq(denied.blocked.length(), 3)
  assert_true(denied.blocked.contains(EmptyGraph))
  assert_true(
    denied.blocked.contains(TargetLost(Iri("urn:Required"), Iri("urn:a"))),
  )
  assert_eq(s.graph().size(), 2)
  assert_eq(s.report().reused, 2)
  denied.blocked.clear()
  assert_false(d.preview().can_commit)
  d.discard()
  let mut closed = false
  d.stage([], []) catch {
    ValidationFailure(_) => closed = true
  }
  assert_true(closed)
  let normal = s.draft()
  normal.stage([], s.graph().triples())
  assert_true(normal.commit().inspection.committed)
  assert_eq(s.graph().size(), 0)
}

///|
test "required pairs include initially missing targets, preserve identities and isolate input" {
  let s = draft_session()
  let shape = Iri("urn:Required")
  let pairs = [(shape, Iri("urn:c")), (shape, Iri("urn:c"))]
  let d = s.draft(required_targets=pairs)
  pairs.clear()
  d.stage([named("a"), named("b"), named("c")], [])
  let refusal = d.commit()
  assert_eq(refusal.blocked, [RequiredTargetMissing(shape, Iri("urn:c"))])
  d.stage([membership("c")], [])
  assert_true(d.commit().inspection.committed)
  assert_eq(s.report().reused, 3)
}

///|
test "no stale overwrite through regular, explained or draft commits" {
  for mode in [0, 1, 2] {
    let s = draft_session()
    let d = s.draft()
    d.stage([], s.graph().triples())
    let fix = [named("a"), named("b")]
    if mode == 0 {
      ignore(s.apply(fix, []))
    } else if mode == 1 {
      ignore(s.apply_explained(fix, []))
    } else {
      let writer = s.draft()
      writer.stage(fix, [])
      ignore(writer.commit())
    }
    let mut failures = 0
    ignore(d.commit()) catch {
      ValidationFailure(_) => failures = failures + 1
    }
    ignore(d.undo()) catch {
      ValidationFailure(_) => failures = failures + 1
    }
    ignore(d.preview()) catch {
      ValidationFailure(_) => failures = failures + 1
    }
    assert_eq(failures, 3)
    assert_eq(s.graph().size(), 4)
    d.discard()
  }
}

///|
test "a failed draft validation can be undone without losing preceding repairs" {
  let s = draft_session()
  let d = s.draft()
  d.stage([named("a"), named("b")], [])
  d.stage([impact_edge(Iri("urn:a"), sh + "shapesGraph", Iri("urn:other"))], [])
  let mut failed = false
  ignore(d.commit()) catch {
    ValidationFailure(_) => failed = true
  }
  assert_true(failed)
  assert_eq(s.graph().size(), 2)
  assert_true(d.undo())
  assert_true(d.commit().inspection.committed)
}

///|
test "ordered draft collapse equals sequential RDF set editing including spelling and cancellations" {
  let s = draft_session()
  let d = s.draft()
  let edges = [
    named("a"),
    named("b"),
    named("c"),
    membership("a"),
    membership("b"),
    impact_edge(
      Iri("urn:a"),
      "urn:p",
      Literal("Hi", rdf + "langString", Some("EN")),
    ),
    impact_edge(Iri("urn:a"), "urn:p", lang_literal("Hi", "en")),
  ]
  let mut oracle = s.graph()
  for i in 0..<128 {
    let add = [edges[(i * 5 + 1) % 7], edges[i / 3 % 7]]
    let remove = [edges[i * 3 % 7], edges[i / 5 % 7]]
    let left = oracle.triples().filter(t => !remove.contains(t))
    left.append(add)
    oracle = Graph::new(left)
    d.stage(add, remove)
    let review = d.preview()
    assert_eq(review.inspection.candidate.to_ntriples(), oracle.to_ntriples())
    assert_eq(review.inspection.report.results, s.plan.validate(oracle).results)
    assert_eq(s.graph().size(), 2)
  }
}
