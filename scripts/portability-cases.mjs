import assert from 'node:assert/strict';

// Run every original input unmodified. These additional probes isolate one
// boundary at a time and exercise the opposite verdict too. They are never
// used to transform production data or to replace a failed comparison.
export function portabilityCases(originals, expected) {
  const probes = [], rules = new Map();
  function pair(name, code, reason, same, other, otherExpected) {
    const source=originals.find(c=>c.name===name);
    assert(source,name);
    assert(!rules.has(name));
    rules.set(name,{code,reason});
    for(const [kind,change,expectation] of [['parallel',same,source.expected],['counter',other,otherExpected]]) {
      const {shapes=source.shapes,data=source.data}=change(source);
      assert(shapes!==source.shapes || data!==source.data, name+' unchanged control');
      assert.equal(expectation.conforms===source.expected.conforms,kind==='parallel');
      probes.push({name:'control/'+kind+'/'+name,group:'portability-control',shapes,data,
        shapesBase:source.shapesBase,dataBase:source.dataBase,expected:expectation});
    }
  }
  const fail=component=>expected(false,component+'ConstraintComponent');
  const ok=expected(true);
  const replace=(field,from,to)=>item=>{
    assert(item[field].includes(from),item.name+' changed fixture');
    return {[field]:item[field].replace(from,to)};
  };
  for (const [name,limit,value] of [
    ['integer-above-binary64-precision','9007199254740992','9007199254740993'],
    ['decimal-exact-order','0.1000000000000000000000000000000001','0.1000000000000000000000000000000002'],
  ]) {
    // Translate by the boundary and scale equally, never parse through Number.
    assert.equal(limit.length,value.length);
    const gap=BigInt(value.replace('.',''))-BigInt(limit.replace('.',''));
    assert.equal(gap,1n);
    const suffix=limit.includes('.')?'.0':'';
    const shift=n=>item=>({
      ...replace('shapes',limit,'0'+suffix)(item),
      ...replace('data',value,n.toString()+suffix)(item),
    });
    pair(name,'numeric-precision','Translate the two operands by the bound and scale by the same power of ten. Check equality at zero.',
      shift(gap),shift(0n),fail('MinExclusive'));
  }
  pair('float-infinity','infinite-bound','Finite comparisons above and at 1 isolate lexical INF support. They cannot substitute for the original infinity check.',
    replace('data','"INF"','"2.0E0"'),replace('data','"INF"','"1.0E0"'),fail('MinExclusive'));
  const all=replace('shapes','"^a.*c$"; sh:flags "s"','"^a[\\\\s\\\\S]*c$"');
  pair('regex-dot-all','dot-all','Cover all characters with the union of whitespace and non-whitespace. A trailing mismatch must still fail.',
    all,item=>({...all(item),...replace('data','nc"','nd"')(item)}),fail('Pattern'));
  const lower=replace('shapes','("EN")','("en")');
  pair('language-range-case-insensitive','language-range-case','Lower-case the language range. A French value must be rejected.',
    lower,item=>({...lower(item),...replace('data','@EN-us','@fr')(item)}),fail('LanguageIn'));
  pair('implicit-class-requires-shape-instance','implicit-class','Remove the independent class declaration, then test a class explicitly declared a node shape.',
    replace('shapes','a <http://www.w3.org/2000/01/rdf-schema#Class>; ',''),replace('shapes','; sh:class',' , sh:NodeShape; sh:class'),fail('Class'));
  const explicitZero=replace('shapes','ex:other; sh:qualifiedValueShape','ex:other; sh:qualifiedMinCount 0; sh:qualifiedValueShape');
  pair('qualified-sibling-without-count','qualified-without-count','The total sibling rule has an explicit zero minimum. Removing its class membership restores disjoint counting.',
    explicitZero,item=>({...explicitZero(item),...replace('data','ex:TypeA, ex:TypeB','ex:TypeA')(item)}),ok);
  const unique='w3c/property/uniqueLang-002.ttl';
  if(originals.some(c=>c.name===unique)) {
    pair(unique,'unique-lang-one','Use explicit false and true on copies of the official input. Keep its distinct original boolean spelling in the primary run.',
      replace('shapes','"1"^^xsd:boolean','false'),replace('shapes','"1"^^xsd:boolean','true'),fail('UniqueLang'));
  }
  return {rules,probes};
}
