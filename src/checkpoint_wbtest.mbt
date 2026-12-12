///|
fn reject_checkpoint(draft : Draft, text : String) -> Unit raise {
  let count = draft.step_count()
  let mut failed = false
  ignore(draft.restore(text)) catch {
    ValidationFailure(_) => failed = true
  }
  assert_true(failed)
  assert_eq(draft.step_count(), count)
}

///|
test "guarded recovery validates again and continues a previously rejected draft" {
  let s = draft_session()
  let original = s.guarded_draft()
  let first = named("a")
  let extra = impact_edge(
    Blank("from"),
    "urn:label",
    lang_literal("雪\n⛄", "zh"),
  )
  original.stage([first, extra], [])
  original.stage([impact_edge(Iri("urn:a"), "urn:link", Blank("from"))], [])
  assert_false(original.commit().can_commit)
  let text = original.checkpoint()
  original.discard()
  let reopened = draft_session()
  let d = reopened.guarded_draft()
  let preview = d.restore(text)
  assert_false(preview.can_commit)
  assert_false(preview.inspection.committed)
  assert_eq(preview.step_count, 2)
  assert_eq(reopened.graph().size(), 2)
  assert_eq(
    preview.inspection.report.results,
    reopened.plan.validate(preview.inspection.candidate).results,
  )
  reject_checkpoint(d, text)
  assert_true(d.undo())
  d.stage([named("b")], [])
  assert_true(d.commit().inspection.committed)
  assert_eq(reopened.graph().objects(Blank("from"), "urn:label"), [extra.object])
  reject_checkpoint(d, text)
}

///|
test "restoring to a different policy, graph, plan or timezone fails closed" {
  let s = draft_session()
  let prior = s.guarded_draft()
  prior.stage([named("a"), named("b")], [])
  let text = prior.checkpoint()
  reject_checkpoint(s.draft(), text)
  reject_checkpoint(
    s.guarded_draft(required_targets=[(Iri("urn:S"), Iri("urn:b"))]),
    text,
  )
  let other = Session::new(compile(Graph::new([])).unwrap(), s.graph())
  reject_checkpoint(other.guarded_draft(), text)
  let plan = compile(
    Graph::new(s.plan.source_triples),
    implicit_timezone=Some(0),
  ).unwrap()
  reject_checkpoint(Session::new(plan, s.graph()).guarded_draft(), text)
  let edit = s.guarded_draft()
  assert_true(prior.commit().inspection.committed)
  reject_checkpoint(edit, text)
  reject_checkpoint(s.guarded_draft(), text)
  assert_eq(s.graph().size(), 4)
}

///|
test "partial decode or failed preview cannot install checkpoint steps" {
  let s = draft_session()
  let d = s.guarded_draft()
  let invalid = s.guarded_draft()
  invalid.stage([named("a")], [])
  invalid.stage(
    [impact_edge(Iri("urn:x"), sh + "shapesGraph", Iri("urn:different"))],
    [],
  )
  let text = invalid.checkpoint()
  reject_checkpoint(d, text)
  reject_checkpoint(d, text.replace_all(old="GraphDraft/1", new="GraphDraft/2"))
  reject_checkpoint(
    d,
    text
    .replace_all(old="urn:different", new="urn:other")
    .replace_all(old="NamedNode", new="Unknown"),
  )
  reject_checkpoint(d, "{}")
  reject_checkpoint(d, "[")
  assert_eq(d.step_count(), 0)
  assert_eq(s.graph().size(), 2)
  assert_eq(s.report().reused, 2)
  let edited = s.guarded_draft()
  edited.stage([named("a")], [])
  let valid = edited.checkpoint()
  reject_checkpoint(d, valid.replace_all(old="Literal", new="oops"))
  assert_eq(d.restore(valid).step_count, 1)
}
