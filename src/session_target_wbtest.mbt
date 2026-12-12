///|
test "preview index retains untouched types, hides empty buckets and never chains" {
  let s = draft_session()
  let owner = s.graph().to_ntriples()
  let original = s.explain([named("a"), named("b")], [])
  let g = original.candidate
  assert_true(g.base is Some(_))
  assert_true(s.plan.validate(g).conforms)
  assert_eq(s.plan.validate(g).checked, 2)
  let second = Session::new(s.plan, g)
  assert_true(second.graph().base is None)
  let inspection = second.explain([membership("c")], [
    membership("b"),
    named("a"),
  ])
  let next = inspection.candidate
  let expected = Graph::new([membership("a"), named("b"), membership("c")])
  round2_assert_graph(next, expected, g.triples() + [membership("c")])
  assert_eq(inspection.report.results, s.plan.validate(expected).results)
  assert_eq(inspection.report.checked, 2)
  assert_true(
    inspection.tasks.any(t => {
      t.focus == Iri("urn:b") && t.decision is LeftTarget
    }),
  )
  assert_false(
    second.apply([membership("c")], [membership("b"), named("a")]).committed,
  )
  assert_true(second.report().conforms)
  assert_eq(second.report().reused, 2)
  assert_true(second.apply([membership("c"), named("c")], []).committed)
  assert_eq(second.report().reused, 3)
  assert_eq(g.size(), 4)
  assert_eq(g.subjects(rdf + "type", Iri("urn:Person")).length(), 2)
  assert_eq(s.graph().to_ntriples(), owner)
}

///|
test "subclass edits invalidate cached focuses and target policy sees indirect loss" {
  let s = draft_session()
  let subclass = impact_edge(
    Iri("urn:Worker"),
    rdfs + "subClassOf",
    Iri("urn:Person"),
  )
  let worker = impact_edge(Iri("urn:c"), rdf + "type", Iri("urn:Worker"))
  assert_true(s.apply([worker, named("a"), named("b")], []).committed)
  let entered = s.explain([subclass], [])
  assert_eq(
    entered.report.results,
    s.plan.validate(Graph::new(entered.candidate.triples())).results,
  )
  assert_eq(entered.report.checked, 1)
  assert_eq(entered.report.reused, 2)
  assert_true(s.apply([subclass, named("c")], []).committed)
  let guarded = s.draft(protect_targets=true)
  guarded.stage([], [subclass])
  let refused = guarded.commit()
  assert_true(refused.inspection.report.conforms)
  assert_eq(refused.blocked, [TargetLost(Iri("urn:Required"), Iri("urn:c"))])
  assert_eq(s.report().reused, 3)
  assert_true(s.apply([], [subclass]).committed)
  assert_eq(s.report().reused, 2)
}

///|
test "mixed explicit targets refresh on object edits including empty target sets" {
  let id = Iri("urn:Shape")
  let plan = compile(
    Graph::new([
      impact_edge(id, sh + "targetObjectsOf", Iri("urn:object")),
      impact_edge(id, sh + "targetSubjectsOf", Iri("urn:subject")),
      impact_edge(id, sh + "nodeKind", Iri(sh + "IRI")),
    ]),
  ).unwrap()
  let s = Session::new(plan, Graph::new([]))
  let a = impact_edge(Iri("urn:from"), "urn:object", Iri("urn:alice"))
  let b = impact_edge(Iri("urn:bob"), "urn:subject", Iri("urn:to"))
  let invalid = impact_edge(Iri("urn:from"), "urn:object", literal("not IRI"))
  assert_true(s.apply([a, b], []).committed)
  let preview = s.explain([invalid], [a])
  assert_eq(
    preview.report.results,
    plan.validate(Graph::new([b, invalid])).results,
  )
  assert_eq(preview.report.reused, 1)
  assert_false(s.apply([invalid], [a]).committed)
  assert_eq(s.report().reused, 2)
  assert_true(s.apply([], [a, b]).committed)
  assert_eq(s.report().reused, 0)
  assert_eq(s.preview([b], []).checked, 1)
}
