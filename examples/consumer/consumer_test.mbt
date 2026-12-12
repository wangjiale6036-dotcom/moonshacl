///|
test "public package API compiles rules and atomically repairs a graph" {
  let shapes = @turtle.parse(
      (
        #|@prefix sh: <http://www.w3.org/ns/shacl#> .
        #|<urn:shape> sh:targetNode <urn:item>;
        #| sh:property [sh:path <urn:name>; sh:minCount 1; sh:maxCount 1] .
      ),
      scope="shapes-",
    )
    |> Result::unwrap
  let plan = @moonshacl.compile(shapes) |> Result::unwrap
  let empty = @moonshacl.Graph::new([])
  assert_false(plan.validate(empty).conforms)
  let session = @moonshacl.Session::new(plan, empty)
  let data = @turtle.parse("<urn:item> <urn:name> \"Example\" .")
    |> Result::unwrap
  assert_true(session.preview(data.triples(), []).conforms)
  let view = session.explain(data.triples(), [])
  assert_false(view.committed)
  assert_true(view.report.conforms)
  assert_true(view.tasks[0].decision is Rechecked(_))
  assert_eq(view.candidate.triples(), data.triples())
  view.tasks.clear()
  view.additions.clear()
  assert_eq(session.graph().size(), 0)
  assert_true(session.apply(data.triples(), []).committed)
  assert_eq(session.graph().size(), 1)
  let rejected = session.apply_explained([], data.triples())
  assert_false(rejected.committed)
  assert_eq(rejected.candidate.size(), 0)
  assert_true(rejected.tasks[0].decision is Rechecked(_))
  assert_eq(rejected.report.results[0].focus_node, @moonshacl.Iri("urn:item"))
  assert_true(rejected.report.to_graph().size() > 0)
  assert_eq(session.graph().triples(), data.triples())
  assert_true(session.report().conforms)
  session.graph().triples().clear()
  session.graph().objects(@moonshacl.Iri("urn:item"), "urn:name").clear()
  assert_true(plan.validate(session.graph()).conforms)
  assert_eq(session.graph().size(), 1)
  let draft = session.guarded_draft()
  draft.stage([], data.triples())
  let blocked = draft.commit()
  assert_false(blocked.can_commit)
  assert_eq(blocked.blocked, [@moonshacl.EmptyGraph])
  assert_eq(blocked.diff.added.length(), 1)
  assert_true(draft.undo())
  draft.stage([], data.triples())
  draft.stage(data.triples(), [])
  assert_true(draft.preview().can_commit)
  assert_eq(draft.step_count(), 2)
  let checkpoint = draft.checkpoint()
  draft.discard()
  let recovered = session.guarded_draft()
  let reviewed = recovered.restore(checkpoint)
  assert_true(reviewed.can_commit)
  assert_false(reviewed.inspection.committed)
  assert_eq(recovered.step_count(), 2)
  assert_true(recovered.commit().inspection.committed)
  assert_eq(session.report().diff(session.report()).added.length(), 0)
}
