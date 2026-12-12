///|
test "Short Turtle literals reject raw breaks, long and escaped forms round trip" {
  for delim in ["'", "\""] {
    let start = "<urn:item> <urn:p> "
    let long = delim + delim + delim
    for line_break in ["\n", "\r", "\r\n"] {
      assert_true(
        @turtle.parse(start + delim + "a" + line_break + "b" + delim + " .")
        is Err(_),
      )
      let graph = @turtle.parse(
        start + long + "a" + line_break + "b" + long + " .",
      ).unwrap()
      assert_eq(graph.objects(@moonshacl.Iri("urn:item"), "urn:p"), [
        @moonshacl.literal("a" + line_break + "b"),
      ])
      assert_eq(
        @turtle.parse(graph.to_ntriples()).unwrap().triples(),
        graph.triples(),
      )
    }
    let escaped = @turtle.parse(start + delim + "a\\nb" + delim + " .").unwrap()
    assert_eq(escaped.objects(@moonshacl.Iri("urn:item"), "urn:p"), [
      @moonshacl.literal("a\nb"),
    ])
  }
}
