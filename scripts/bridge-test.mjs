import assert from 'node:assert/strict';
import fs from 'node:fs';
import {request} from '../dist/moonshacl.mjs';
const run = value => JSON.parse(request(JSON.stringify(value)));
for (const value of [null,[],0,{}, {data:''},{shapes:''},{shapes:3,data:''},{shapes:'',data:null},{shapes:'',data:'',operation:3},{shapes:'',data:'',operation:'unknown'},{shapes:'',data:'',operation:'update'}]) {
  assert.equal(run(value).status,'request-error',JSON.stringify(value));
}
assert.equal(JSON.parse(request('{invalid')).status,'request-error');
assert.equal(run({shapes:'',data:''}).report.conforms,true);
assert.equal(run({shapes:'<urn:S> <http://www.w3.org/ns/shacl#targetNode> <urn:x>; <http://www.w3.org/ns/shacl#nodeKind> <http://www.w3.org/ns/shacl#Literal> .',data:''}).report.conforms,false);
assert.equal(run({shapes:'@broken',data:''}).status,'parse-error');
assert.equal(run({shapes:fs.readFileSync('examples/people-shapes.ttl','utf8'),data:'@broken'}).status,'parse-error');
assert.equal(run({operation:'update',shapes:'',data:'',additions:'_:x <urn:p> "value" .',removals:''}).status,'request-error');
let checks=17;
const sh='http://www.w3.org/ns/shacl#', owl='http://www.w3.org/2002/07/owl#';
const shapes=`<urn:root> <${owl}imports> <urn:a> .`;
const resources={
  'urn:a':`<urn:a> <${owl}imports> <urn:b> . _:s <${sh}targetNode> <urn:item>; <${sh}nodeKind> <${sh}IRI> .`,
  'urn:b':`<urn:b> <${owl}imports> <urn:a> . _:s <${sh}targetNode> <urn:item>; <${sh}nodeKind> <${sh}Literal> .`,
};
const check=(actual,expected)=>{ assert.deepEqual(actual,expected); checks++; };
check(run({shapes:'',data:'',strict:'yes'}).status,'request-error');
check(run({shapes:'',data:'',resources:[]}).status,'request-error');
check(run({shapes:'',data:'',resources:{'urn:a':2}}).status,'request-error');
check(run({shapes,data:''}).status,'resource-error');
check(run({shapes,data:'',resources:{'urn:a':resources['urn:a']}}).status,'resource-error');
const imported=run({shapes,data:'',resources});
check(imported.status,'validated');check(imported.report.results.length,1);
const linked=run({shapes:'',data:`<urn:data> <${sh}shapesGraph> <urn:a> .`,resources});
check(linked.status,'validated');check(linked.report.results.length,1);
const extension=fs.readFileSync('examples/unsupported-shapes.ttl','utf8');
check(run({shapes:extension,data:''}).diagnostics.length>0,true);
check(run({shapes:extension,data:'',strict:true}).status,'unsupported-or-invalid-shapes');
check(run({shapes:`<urn:o> <${sh}entailment> <urn:unknown> .`,data:''}).status,'unsupported-or-invalid-shapes');
check(run({shapes:`<urn:S> <${sh}targetNode> ""; <${sh}pattern> "(){2147483647}" .`,data:''}).status,'validation-failure');
const dateShapes=`@prefix xsd: <http://www.w3.org/2001/XMLSchema#> . <urn:S> <${sh}targetNode> "2002-10-10T12:00:00-05:00"^^xsd:dateTime; <${sh}minInclusive> "2002-10-10T12:00:00"^^xsd:dateTime .`;
check(run({shapes:dateShapes,data:''}).report.conforms,false);
check(run({shapes:dateShapes,data:'',implicitTimezoneMinutes:0}).report.conforms,true);
check(run({shapes:dateShapes,data:'',implicitTimezoneMinutes:900}).status,'request-error');
check(run({shapes:dateShapes,data:'',implicitTimezoneMinutes:0.5}).status,'request-error');
const rootText=`<urn:root> <${owl}imports> <urn:child> . <urn:S> <${sh}targetNode> <urn:x>; <${sh}property> [<${sh}path> <urn:p>; <${sh}minCount> 1] .`;
const rootCycle={shapes:rootText,shapesBase:'urn:root',data:'',resources:{'urn:child':`<urn:child> <${owl}imports> <urn:root> .`}};
check(run(rootCycle).report.results.length,1);
check(run({...rootCycle,resources:{...rootCycle.resources,'urn:root':rootText}}).report.results.length,1);
check(run({...rootCycle,resources:{...rootCycle.resources,'urn:root':''}}).status,'resource-error');
const deepShapes=`<urn:level0> <${sh}targetNode> <urn:focus> . `+Array.from({length:1024},(_,i)=>`<urn:level${i}> <${sh}node> <urn:level${i+1}> .`).join('\n');
check(run({shapes:deepShapes,data:''}).status,'validation-failure');
const link = `<urn:doc> <${sh}shapesGraph> <urn:a> .`;
const delta = {shapes:'',data:'',additions:link,removals:''};
for (const operation of ['preview','update']) {
  for (const input of [delta, {...delta,resources}, {...delta,data:link,additions:'',removals:link,resources}]) {
    const failure=run({...input,operation});
    check(failure.status,'validation-failure');
    check('report' in failure || 'committed' in failure,false);
  }
}
const same=run({...delta,data:link,removals:link,resources,operation:'preview'});
check(same.report.results.length,1);
check(same.impact.removals,[]);
check(same.impact.additions,[]);
check(run({operation:'preview',shapes:'',data:'',additions:''}).status,'request-error');
check(run({...delta,operation:'preview',additions:'<urn:s> <urn:p> [] .'}).status,'request-error');
const read = f => fs.readFileSync('examples/'+f+'.ttl','utf8');
const proposal = {shapes:read('people-shapes'), data:read('people-data'), additions:read('add-shared-name'), removals:read('remove-shared-name')};
const preview = run({...proposal,operation:'preview'});
const applied = run({...proposal,operation:'update'});
check(preview.status,'previewed');
check(preview.committed,false);
check(preview.report.conforms,true);
check(preview.graphRdf,run({operation:'audit',shapes:'',data:proposal.data}).dataRdf);
check(preview.candidateRdf,applied.graphRdf);
check(preview.impact,applied.impact);
check(preview.report,applied.report);
check(preview.impact.tasks.map(t=>t.decision).sort(),['rechecked','rechecked','reused']);
check(preview.impact.tasks.filter(t=>t.decision==='rechecked').every(t=>t.changedReads.length===1 &&
  t.changedReads[0].subject.value==='https://example.org/acme' && t.changedReads[0].predicate==='https://example.org/name'),true);
const failed = run({...proposal,operation:'preview',additions:''});
check(failed.report.conforms,false);
check(failed.report.results,run({shapes:proposal.shapes,data:failed.candidateRdf}).report.results);
check(failed.graphRdf,preview.graphRdf);
check(failed.diff.added,failed.report.results);
const catalogue=read('real-catalogue/data');
const urls=catalogue.split(/\r?\n/).filter(line=>line.includes('#accessURL>'));
const broken=catalogue.replace(urls[0],'').replace(urls[1],'');
const edit={operation:'preview',strict:true,shapes:read('real-catalogue/application-shapes'),data:broken,additions:urls[0],removals:urls[2]};
const changed=run(edit);
check([changed.before.results.length,changed.report.results.length],[4,4]);
for (const [group,index] of [['resolved',0],['persistent',1],['added',2]]) {
  const iri=urls[index].split('>')[0].slice(1);
  check(changed.diff[group].length,2);
  check(changed.diff[group].every(r=>r.focusNode.value===iri||r.value?.value===iri),true);
}
check(changed.diff,run({...edit,operation:'update'}).diff);
check(changed.diff.uncertainBefore,[]);
check(changed.diff.uncertainAfter,[]);
const base={operation:'update',shapes:edit.shapes,data:catalogue,strict:true};
const step=(additions='',removals='')=>({additions,removals});
const type=catalogue.split(/\r?\n/).find(l=>l.includes('#Dataset>'));
const title=catalogue.split(/\r?\n/).find(l=>l.includes('/title>'));
const steps=[step('',title),step('',type)];
const pair={shape:'urn:moonshacl:catalogue-import:Dataset',focus:type.split('>')[0].slice(1)};
const protectedResult=run({...base,steps,policy:{protectTargets:true}});
check(protectedResult.report.conforms,true);
check(protectedResult.canCommit,false);
check(protectedResult.committed,false);
check(protectedResult.graphTriples,31);
check(protectedResult.blocked.map(b=>b.code),['target-lost']);
check(run({...base,steps,policy:{requiredTargets:[pair]}}).blocked[0].code,'missing-required-target');
check(run({...base,steps}).graphTriples,29);
check(run({...base,steps:[step('',catalogue)],policy:{nonempty:true}}).blocked,[{code:'empty-graph'}]);
check(run({...base,steps:[...steps,step(title),step(type)],policy:{protectTargets:true}}).committed,true);
check(run({...base,steps:[]}).stepCount,0);
check(run({...base,steps:[step(urls[0]),step('@broken')]}).status,'parse-error');
check(run({...base,steps:[step('',type),step('_:b <urn:p> "s" .')]}).status,'request-error');
for (const invalid of [{steps:null},{steps:[null]},{steps:[{additions:''}]},{steps:[{...step(),typo:1}]},
  {steps,additions:''},{steps,operation:'validate'},{steps,policy:[]},{steps,policy:{protectTargets:'true'}},
  {steps,policy:{nonempty:1}},{steps,policy:{requiredTargets:[{}]}},{steps,policy:{protectTarget:true}}]) {
  check(run({...base,...invalid}).status,'request-error');
}
const riskShapes='<urn:S> <'+sh+'targetNode> <urn:s>; <'+sh+'path> <urn:p>; <'+sh+'minExclusive> 0 .';
const riskyData='<urn:s> <urn:p> 9007199254740993, 9007199254740994, "INF"^^<http://www.w3.org/2001/XMLSchema#double> .';
const risks=run({operation:'audit',strict:true,shapes:riskShapes,data:riskyData});
check(risks.status,'supported');
check(risks.diagnostics,[]);
check(risks.portability.map(r=>r.code).sort(),['infinite-bound','numeric-precision']);
check(risks.portability.every(r=>r.node.value==='urn:s' && r.predicate==='urn:p' && r.graph==='data'),true);
check(run({operation:'audit',shapes:riskShapes}).portability,[]);
check(run({operation:'audit',shapes:'',data:riskyData}).portability,[]);
check(run({shapes:riskShapes,data:riskyData,strict:true}).report.conforms,true);
fs.mkdirSync('artifacts',{recursive:true});
fs.writeFileSync('artifacts/bridge-checks.json',JSON.stringify({checks,passed:checks,failed:0},null,2)+'\n');
console.log(`${checks}/${checks} JSON bridge boundary checks passed.`);
