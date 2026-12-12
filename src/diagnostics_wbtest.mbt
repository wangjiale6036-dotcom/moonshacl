///|
test "extensions are reported once per node and predicate in both modes" {
  let a = Iri("urn:a")
  let b = Iri("urn:b")
  let graph = Graph::new([
    impact_edge(a, sh + "targetNode", b),
    impact_edge(b, sh + "targetNode", a),
    impact_edge(a, sh + "sparql", Blank("q")),
    impact_edge(a, sh + "sparql", Blank("r")),
    impact_edge(a, sh + "js", Blank("code")),
    impact_edge(b, sh + "sparql", Blank("s")),
  ])
  let notices = compile(graph).unwrap().diagnostics()
  assert_eq(notices.length(), 3)
  match compile(graph, strict=true) {
    Ok(_) => fail("strict compilation ignored an extension")
    Err(problems) => assert_eq(problems, notices)
  }
}
