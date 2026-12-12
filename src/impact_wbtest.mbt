///|
fn impact_edge(s : Term, p : String, o : Term) -> Triple {
  { subject: s, predicate: p, object: o, }
}

///|
test "Explained graph changes include roots entering and leaving the target set" {
  let shape = Iri("urn:S")
  let a = Iri("urn:a")
  let b = Iri("urn:b")
  let c = Iri("urn:c")
  let mark = fn(node) { impact_edge(node, "urn:member", literal("yes")) }
  let plan = compile(
    Graph::new([
      impact_edge(shape, sh + "targetSubjectsOf", Iri("urn:member")),
      impact_edge(shape, sh + "nodeKind", Iri(sh + "IRI")),
    ]),
  ).unwrap()
  let session = Session::new(plan, Graph::new([mark(a), mark(b)]))
  let trace = session.explain([mark(c), mark(b), mark(c)], [mark(a), mark(a)])
  assert_false(trace.committed)
  assert_true(trace.report.conforms)
  assert_eq(trace.report.checked, 1)
  assert_eq(trace.report.reused, 1)
  assert_eq(trace.additions, [mark(c)])
  assert_eq(trace.removals, [mark(a)])
  assert_eq(trace.tasks.length(), 3)
  assert_true(trace.tasks.any(t => t.focus == c && t.decision is EnteredTarget))
  assert_true(trace.tasks.any(t => t.focus == a && t.decision is LeftTarget))
  assert_true(trace.tasks.any(t => t.focus == b && t.decision is Reused))
  assert_eq(trace.candidate.triples(), [mark(b), mark(c)])
  assert_eq(session.graph().triples(), [mark(a), mark(b)])
  let saved = session.apply_explained([mark(c)], [mark(a)])
  assert_true(saved.committed)
  assert_eq(saved.tasks, trace.tasks)
  saved.tasks.clear()
  assert_eq(session.graph().triples(), trace.candidate.triples())
  assert_eq(session.report().reused, 2)
}

///|
test "Inverse absence, repeated reads and closed shapes explain invalidation" {
  let root = Iri("urn:S")
  let focus = Iri("urn:target")
  let property = Blank("prop")
  let path = Blank("inverse")
  let plan = compile(
    Graph::new([
      impact_edge(root, sh + "targetNode", focus),
      impact_edge(root, sh + "property", property),
      impact_edge(root, sh + "closed", Literal("true", xsd + "boolean", None)),
      impact_edge(property, sh + "path", path),
      impact_edge(path, sh + "inversePath", Iri("urn:p")),
      impact_edge(
        property,
        sh + "minCount",
        Literal("1", xsd + "integer", None),
      ),
      impact_edge(property, sh + "equals", Iri("urn:q")),
      impact_edge(property, sh + "disjoint", Iri("urn:q")),
    ]),
  ).unwrap()
  let session = Session::new(plan, Graph::new([]))
  let inbound = impact_edge(Iri("urn:from"), "urn:p", focus)
  let outgoing = impact_edge(focus, "urn:q", Iri("urn:from"))
  let preview = session.explain([inbound, outgoing], [])
  assert_false(preview.report.conforms)
  assert_eq(preview.report.results, plan.validate(preview.candidate).results)
  match preview.tasks[0].decision {
    Rechecked(hits) => {
      assert_eq(hits.length(), 3)
      assert_true(hits.contains(Subjects("urn:p", focus)))
      assert_true(hits.contains(Objects(focus, "urn:q")))
      assert_true(hits.contains(Outgoing(focus)))
      hits.clear()
    }
    _ => fail("expected recheck")
  }
  preview.report.results.clear()
  let rejected = session.apply_explained([inbound, outgoing], [])
  assert_false(rejected.committed)
  assert_true(
    rejected.tasks[0].decision is Rechecked(hits) && hits.length() == 3,
  )
  assert_eq(session.graph().size(), 0)
  assert_eq(session.report().results.length(), 1)
}

///|
test "A fixed-plan transaction cannot switch its shapes resources" {
  let link = impact_edge(Iri("urn:data"), sh + "shapesGraph", Iri("urn:rules"))
  let new_link = { ..link, object: Iri("urn:replacement"), }
  let plan = compile(
    Graph::new([impact_edge(Iri("urn:S"), sh + "targetNode", Iri("urn:data"))]),
  ).unwrap()
  let session = Session::new(plan, Graph::new([link]))
  for (add, remove) in [([new_link], []), ([], [link]), ([new_link], [link])] {
    let mut failures = 0
    ignore(session.apply(add, remove)) catch {
      ValidationFailure(msg) => {
        assert_true(msg.contains("sh:shapesGraph"))
        failures = failures + 1
      }
    }
    ignore(session.preview(add, remove)) catch {
      ValidationFailure(_) => failures = failures + 1
    }
    ignore(session.explain(add, remove)) catch {
      ValidationFailure(_) => failures = failures + 1
    }
    ignore(session.apply_explained(add, remove)) catch {
      ValidationFailure(_) => failures = failures + 1
    }
    assert_eq(failures, 4)
    assert_eq(session.graph().triples(), [link])
    assert_eq(session.report().reused, 1)
  }
  let net_zero = session.apply_explained([link, link], [link, new_link])
  assert_true(net_zero.committed)
  assert_true(net_zero.additions.is_empty() && net_zero.removals.is_empty())
  assert_eq(net_zero.report.reused, 1)
}

///|
test "RDF-equivalent spelling changes are not dependency changes" {
  let root = Iri("urn:S")
  let focus = Iri("urn:item")
  let plan = compile(
    Graph::new([
      impact_edge(root, sh + "targetNode", focus),
      impact_edge(root, sh + "path", Iri("urn:p")),
      impact_edge(root, sh + "hasValue", lang_literal("abc", "en")),
    ]),
  ).unwrap()
  let old = impact_edge(
    focus,
    "urn:p",
    Literal("abc", rdf + "langString", Some("EN")),
  )
  let lower = { ..old, object: lang_literal("abc", "en"), }
  let session = Session::new(plan, Graph::new([old]))
  let result = session.apply_explained([lower], [old])
  assert_true(result.committed)
  assert_true(result.additions.is_empty() && result.removals.is_empty())
  assert_true(result.tasks[0].decision is Reused)
  assert_true(session.graph().to_ntriples().contains("@en"))
}
