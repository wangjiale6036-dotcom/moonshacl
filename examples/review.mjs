// Offline check for the source build and the prebuilt distribution.
// No npm imports, subprocess, registry, browser or validation service.
import assert from 'node:assert/strict';
import fs from 'node:fs';
import {request} from '../dist/moonshacl.mjs';

const read = name => fs.readFileSync(new URL(name,import.meta.url),'utf8');
const checks=[];
const validate=(shapes,data)=>{
  const output=JSON.parse(request(JSON.stringify({shapes,data,strict:true})));
  assert.equal(output.status,'validated',output.message);
  return output.report;
};
function exercise(label,shapes,data,removals,additions,affected) {
  const run=(operation,additions)=>JSON.parse(request(JSON.stringify({
    operation,shapes,data,removals,additions,strict:true,
  })));
  assert.equal(validate(shapes,data).conforms,true);
  const rejected=run('update','');
  assert.equal(rejected.status,'updated');
  assert.equal(rejected.committed,false);
  assert.equal(rejected.report.results.length,affected);
  const original=JSON.parse(request(JSON.stringify({operation:'audit',shapes,data,strict:true})));
  assert.equal(original.status,'supported');
  assert.equal(rejected.graphRdf,original.dataRdf);
  assert.deepEqual(rejected.report.results,validate(shapes,rejected.candidateRdf).results);
  const preview=run('preview',additions);
  assert.equal(preview.status,'previewed');
  assert.equal(preview.committed,false);
  assert.equal(preview.graphRdf,rejected.graphRdf);
  assert.equal(preview.report.conforms,true);
  const saved=run('update',additions);
  assert.equal(saved.committed,true);
  assert.equal(saved.graphRdf,preview.candidateRdf);
  assert.notEqual(saved.graphRdf,preview.graphRdf);
  assert.equal(validate(shapes,saved.graphRdf).conforms,true);
  checks.push({label,rejected:rejected.report.results.length,previewCommitted:preview.committed,
    committed:saved.committed,readback:true,...rejected.report.work});
  return rejected;
}

const people=exercise('shared company',read('people-shapes.ttl'),read('people-data.ttl'),
  read('remove-shared-name.ttl'),read('add-shared-name.ttl'),2);
assert.deepEqual(people.report.work,{checked:2,reused:1});
assert.deepEqual(people.impact.tasks.filter(t=>t.decision==='rechecked')
  .map(t=>t.focusNode.value).sort(),['https://example.org/alice','https://example.org/bob']);
assert.equal(people.impact.tasks.find(t=>t.decision==='reused').focusNode.value,'https://example.org/carol');
const catalogue=exercise('public catalogue',read('real-catalogue/application-shapes.ttl'),
  read('real-catalogue/data.ttl'),read('real-catalogue/remove-access-url.ttl'),
  read('real-catalogue/repair-access-url.ttl'),2);
assert(catalogue.report.results.some(r=>r.resultPath?.predicate==='http://www.w3.org/ns/dcat#accessURL'));
const strict=JSON.parse(request(JSON.stringify({operation:'audit',shapes:read('unsupported-shapes.ttl'),strict:true})));
assert.equal(strict.status,'unsupported-or-invalid-shapes');
assert.equal(strict.report,undefined);
checks.push({label:'strict audit',extensionRejected:true});
console.log(JSON.stringify({version:JSON.parse(read('../package.json')).version,passed:checks.length,checks},null,2));
