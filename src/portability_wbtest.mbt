///|
test "portability audit is read-only, scoped and deduplicated on every backend" {
  let s = Iri("urn:S")
  let x = Iri("urn:x")
  let head = Blank("head")
  let shapes = Graph::new([
    impact_edge(s, sh + "minExclusive", literal("x")),
    impact_edge(s, sh + "languageIn", head),
    impact_edge(head, rdf + "first", literal("EN-us")),
    impact_edge(head, rdf + "rest", Iri(rdf + "nil")),
    impact_edge(s, sh + "flags", literal("is")),
    impact_edge(s, sh + "qualifiedValueShape", x),
    impact_edge(s, sh + "uniqueLang", Literal("1", xsd + "boolean", None)),
    impact_edge(s, rdf + "type", Iri(rdfs + "Class")),
  ])
  let data = Graph::new([
    impact_edge(x, "urn:p", Literal("9007199254740993", xsd + "integer", None)),
    impact_edge(x, "urn:p", Literal("9007199254740994", xsd + "integer", None)),
    impact_edge(
      x,
      "urn:q",
      Literal("0.10000000000000000001", xsd + "decimal", None),
    ),
    impact_edge(x, "urn:p", Literal("INF", xsd + "double", None)),
  ])
  let before = data.to_ntriples()
  let codes = shapes.portability(data).map(n => n.code)
  let expected = [
    "dot-all", "implicit-class", "infinite-bound", "language-range-case", "numeric-precision",
    "numeric-precision", "qualified-without-count", "unique-lang-one",
  ]
  codes.sort()
  expected.sort()
  assert_eq(codes, expected)
  assert_eq(data.to_ntriples(), before)
  assert_eq(Graph::new([]).portability(data).length(), 0)
}

///|
test "portability tolerates cyclic lists and recognizes explicit alternatives" {
  let s = Iri("urn:S")
  let h = Blank("h")
  let shapes = Graph::new([
    impact_edge(s, sh + "languageIn", h),
    impact_edge(h, rdf + "first", literal("en")),
    impact_edge(h, rdf + "rest", h),
    impact_edge(s, sh + "uniqueLang", Literal("true", xsd + "boolean", None)),
    impact_edge(s, sh + "qualifiedValueShape", Iri("urn:A")),
    impact_edge(
      s,
      sh + "qualifiedMinCount",
      Literal("0", xsd + "integer", None),
    ),
    impact_edge(s, rdf + "type", Iri(rdfs + "Class")),
    impact_edge(s, rdf + "type", Iri(sh + "PropertyShape")),
  ])
  assert_true(shapes.portability(Graph::new([])).is_empty())
}
