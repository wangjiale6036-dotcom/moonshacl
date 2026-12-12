import { spawnSync } from 'node:child_process';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import {Parser} from 'n3';
fs.mkdirSync('artifacts',{recursive:true});
const tmp=fs.mkdtempSync('artifacts/cli-');
fs.writeFileSync(tmp+'/invalid.ttl',Buffer.concat([Buffer.from('<urn:x> <urn:p> "'),Buffer.from([0xff]),Buffer.from('" .')]));
fs.writeFileSync(tmp+'/many.ttl',Array.from({length:4500},(_,i)=>`<urn:row:${i}> <urn:p> "内容 #${i}" .`).join('\n'));
const cases = [
  [0,['audit','examples/people-shapes.ttl']],
  [0,['validate','examples/people-shapes.ttl','examples/people-data.ttl']],
  [1,['update','examples/people-shapes.ttl','examples/people-data.ttl','examples/empty.ttl','examples/remove-shared-name.ttl']],
  [0,['update','examples/people-shapes.ttl','examples/people-data.ttl','examples/add-shared-name.ttl','examples/remove-shared-name.ttl']],
  [0,['validate','fixtures/dcat-ap-3.0.0.ttl','examples/dcat-data.ttl']],
  [1,['update','fixtures/dcat-ap-3.0.0.ttl','examples/dcat-data.ttl','examples/empty.ttl','examples/dcat-remove-access-url.ttl']],
  [2,['validate','examples/unsupported-shapes.ttl','examples/people-data.ttl','--strict']],
  [0,['validate','examples/unsupported-shapes.ttl','examples/people-data.ttl']],
  [2,['validate','examples/missing.ttl','examples/people-data.ttl']],
  [2,['audit','examples/people-shapes.ttl','--rdf']],
  [2,['validate','examples/people-shapes.ttl','examples/people-data.ttl','--rdf','--rdf']],
  [2,['validate','examples/people-shapes.ttl','examples/people-data.ttl','--unknown']],
  [0,['validate','--','examples/people-shapes.ttl','examples/people-data.ttl']],
  [0,['validate','examples/imports/root.ttl','examples/imports/data.ttl','--resources','examples/imports/resources.json']],
  [2,['validate','examples/imports/root.ttl','examples/imports/data.ttl']],
  [2,['audit','examples/people-shapes.ttl','--timezone-minutes','841']],
  [0,['audit','examples/people-shapes.ttl','--timezone-minutes','-480']],
  [2,['audit','examples/people-shapes.ttl','--timezone-minutes','0x10']],
  [2,['audit','examples/people-shapes.ttl','--timezone-minutes','1e2']],
  [2,['validate','examples/empty.ttl',tmp+'/invalid.ttl']],
  [0,['preview','examples/people-shapes.ttl','examples/people-data.ttl','examples/add-shared-name.ttl','examples/remove-shared-name.ttl']],
  [1,['preview','examples/people-shapes.ttl','examples/people-data.ttl','examples/empty.ttl','examples/remove-shared-name.ttl']],
  [1,['preview','examples/people-shapes.ttl','examples/people-data.ttl','examples/empty.ttl','examples/remove-shared-name.ttl','--rdf']],
  [0,['update','examples/empty.ttl',tmp+'/many.ttl','examples/empty.ttl','examples/empty.ttl']],
];
for (const [expected,args] of cases) {
  const r=spawnSync(process.execPath,['cli.mjs',...args],{encoding:'utf8',maxBuffer:8*1024*1024});
  assert.equal(r.status,expected,`${args.join(' ')}\n${r.stdout}\n${r.stderr}`);
  if (args[0]==='preview' && args.includes('--rdf')) {
    const quads=new Parser({format:'N-Triples'}).parse(r.stdout);
    assert.equal(quads.filter(t=>t.predicate.value==='http://www.w3.org/ns/shacl#result').length,2);
    continue;
  }
  const output=JSON.parse(r.stdout||r.stderr);
  if(args[2]===tmp+'/many.ttl') {
    assert.equal(new Parser({format:'N-Triples'}).parse(output.graphRdf).length,4500);
    assert.equal(output.graphRdf,output.candidateRdf);
  }
  if(args[2]===tmp+'/invalid.ttl') assert.match(output.message,/UTF-8/);
  if(args[0]==='preview') {
    assert.equal(output.status,'previewed');
    assert.equal(output.committed,false);
    assert.equal(output.report.conforms,expected===0);
    assert.equal(output.graphTriples,11);
    assert.notEqual(output.candidateRdf,output.graphRdf);
    assert.equal(output.impact.tasks.length,3);
  }
  if (args[0]==='update') assert.equal(output.committed,expected===0);
  if (args[0]==='update'&&expected===1&&args[1].includes('people')) {
    assert.equal(output.report.results.length,2);
    assert.equal(output.report.work.checked,2);
    assert.equal(output.report.work.reused,1);
    assert.equal(output.graphTriples,11);
  }
}
for (const operation of ['validate','preview','update']) {
  const args=['cli.mjs',operation,'examples/unsupported-shapes.ttl','examples/people-data.ttl'];
  if(operation!=='validate') args.push('examples/empty.ttl','examples/empty.ttl');
  const run=(...flags)=>spawnSync(process.execPath,[...args,...flags],{encoding:'utf8'});
  const normal=run(), rdf=run('--rdf'), strict=run('--strict','--rdf');
  assert.equal(rdf.status,0);
  assert.equal(new Parser({format:'N-Triples'}).parse(rdf.stdout).length,2);
  const diagnostics=JSON.parse(normal.stdout).diagnostics;
  assert.equal(diagnostics.length,1);
  assert.deepEqual(JSON.parse(rdf.stderr).diagnostics,diagnostics);
  assert.equal(strict.status,2);
  assert.equal(strict.stdout,'');
  assert.deepEqual(JSON.parse(strict.stderr).problems,diagnostics);
}
const people=['examples/people-shapes.ttl','examples/people-data.ttl'];
const remove=tmp+'/exit.ttl';
fs.writeFileSync(remove,'<https://example.org/alice> a <https://example.org/Person> .');
const guardArgs=['examples/empty.ttl',remove,'--protect-targets'];
const extra=[
  [1,['preview',...people,'examples/empty.ttl',remove,'--guarded']],
  [1,['update',...people,'examples/empty.ttl',people[1],'--guarded']],
  [2,['update',...people,...guardArgs,'--guarded']],
  [2,['validate',...people,'--guarded']],
  [0,['update',...people,'--steps','examples/repair-steps.json','--protect-targets']],
  [1,['preview',...people,...guardArgs,'--rdf']],
  [1,['update',...people,...guardArgs]],
  [1,['preview',...people,'examples/empty.ttl',remove,'--require-target','https://example.org/PersonShape','https://example.org/alice']],
  [1,['update',...people,'examples/empty.ttl',people[1],'--nonempty']],
  [2,['validate',...people,'--protect-targets']],
  [2,['update',...people,'--steps','examples/people-data.ttl']],
  [2,['update',...people,...guardArgs,'--protect-targets']],
];
for (const [status,args] of extra) {
  const r=spawnSync(process.execPath,['cli.mjs',...args],{encoding:'utf8'});
  assert.equal(r.status,status,args.join(' '));
  if(status===2) continue;
  if(args.includes('--rdf')) {
    assert.equal(JSON.parse(r.stderr).blocked[0].code,'target-lost');
    assert.equal(new Parser({format:'N-Triples'}).parse(r.stdout).length,2);
    continue;
  }
  const out=JSON.parse(r.stdout);
  assert.equal(out.report.conforms,true);
  assert.equal(out.canCommit,status===0);
  assert.equal(out.committed,status===0);
  if(status===0) {
    assert.equal(out.stepCount,2);
    assert.match(out.graphRdf,/Acme Limited/);
  } else {
    assert.equal(out.graphTriples,11);
    assert.ok(out.blocked.length);
  }
}
const version=spawnSync(process.execPath,['cli.mjs','--version'],{encoding:'utf8'});
assert.equal(version.status,0);assert.equal(version.stdout.trim(),`MoonSHACL ${JSON.parse(fs.readFileSync('package.json','utf8')).version}`);
fs.mkdirSync('artifacts',{recursive:true});
const audit=spawnSync(process.execPath,['cli.mjs','audit','examples/portability/shapes.ttl','examples/portability/data.ttl','--strict'],{encoding:'utf8'});
assert.equal(audit.status,0,audit.stderr);
const inspection=JSON.parse(audit.stdout);
assert.deepEqual(inspection.diagnostics,[]);
assert.deepEqual(inspection.portability.map(p=>p.code).sort(),['dot-all','infinite-bound','numeric-precision']);
const checks=cases.length+1+9+extra.length+1;
fs.writeFileSync('artifacts/cli-checks.json',JSON.stringify({checks,passed:checks,failed:0},null,2)+'\n');
console.log(`${checks}/${checks} CLI checks passed.`);
