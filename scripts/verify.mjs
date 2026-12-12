import fs from 'node:fs';
import path from 'node:path';
import os from 'node:os';
import crypto from 'node:crypto';
import assert from 'node:assert/strict';
import {spawnSync} from 'node:child_process';
import {moon,moonEnv} from './runtime.mjs';
const outputDir='audit/2026-10-10';
fs.mkdirSync(outputDir,{recursive:true});
function run(binary,args,name) {
  const result=spawnSync(binary,args,{env:moonEnv,encoding:'utf8',maxBuffer:16*1024*1024});
  const text=(result.stdout||'')+(result.stderr||'');
  fs.writeFileSync(`${outputDir}/${name}.log`,text);
  if(result.error||result.status!==0) {
    console.error(text.split(/\r?\n/).filter(line=>line.length<600).slice(-40).join('\n'));
    throw result.error||new Error(`${name} failed (${result.status})`);
  }
  return text;
}
const toolchain=run(moon,['version','--all'],'toolchain');
const compiler=toolchain.match(/^moonc v(\S+)/m)?.[1];
const home=moonEnv.MOON_HOME || path.join(os.homedir(),'.moon');
const accepted=['1.0.0-rc1+3c0520448','1.0.0-rc2+ca74ebe6d'];
assert(accepted.includes(compiler), `Found moonc ${compiler}. Set MOON_HOME to a verified compiler/Core pair: ${accepted.join(' or ')}. See docs/ACCEPTANCE.zh-CN.md.`);
if(process.env.EXPECTED_MOONBIT) assert.equal(compiler,process.env.EXPECTED_MOONBIT,'Wrong compiler in matrix job');
const core=fs.readFileSync(path.join(home,'lib/core/moon.mod'),'utf8').match(/^version\s*=\s*"([^"]+)"/m)?.[1];
assert.equal(core,compiler,'Compiler and Core versions must match');
console.log(`MoonBit compiler and Core ${compiler} verified.`);
run(moon,['fmt','--check'],'fmt-check');
run(moon,['check','--target','all','--deny-warn'],'check');
const dependencyTree=JSON.parse(run(moon,['tree','--json'],'dependency-tree'));
const dependencies=dependencyTree.modules.filter(module=>module.source.kind==='registry')
  .map(({name,version})=>({name,version})).sort((a,b)=>a.name.localeCompare(b.name));
assert.deepEqual(dependencies,[
  {name:'moonbit-community/quickcheck_statemachine',version:'0.0.1'},
  {name:'moonbitlang/async',version:'0.22.4'},
  {name:'moonbitlang/quickcheck',version:'0.15.1'},
  {name:'thy1016/moonttl',version:'0.4.1'},
], 'The rc1-compatible dependency graph has changed; review it before updating this gate.');
const hashes={
  'moonbit-community/quickcheck_statemachine':'9b87a0b6a5416046200b8871f3059313a4936d7e472a3f49f94ca76e80ac34e2',
  'moonbitlang/async':'73b146f0e16c74e7944cfc5576e23b106515888606cb785051db5d5d378f4f78',
  'moonbitlang/quickcheck':'1a12f71effaf5302350f50a5a1f7f38dcafda1366c05697077d5cd0b7225083f',
  'thy1016/moonttl':'48e6c14199066e8ff52ca9da66829d91030877212f7c5c67239e7a0df3f3f8bb',
};
for(const dep of dependencies) {
  const bytes=fs.readFileSync(`.mooncakes/${dep.name}/moon.mod`);
  dep.manifestSHA256=crypto.createHash('sha256').update(bytes).digest('hex');
  assert.equal(dep.manifestSHA256,hashes[dep.name],`${dep.name}: modified registry manifest`);
}
console.log(run(process.execPath,['scripts/verify-fixtures.mjs'],'fixtures').trim());
const rows=[];
for(const target of ['js','wasm-gc','native']) {
  run(moon,['build','--target',target,'--deny-warn'],`build-${target}`);
  const log=run(moon,['test','--target',target,'--deny-warn'],`test-${target}`);
  const conformance=JSON.parse(log.split(/\r?\n/).find(line=>line.startsWith('CONFORMANCE_JSON=')).slice('CONFORMANCE_JSON='.length));
  assert.deepEqual([conformance.passed,conformance.rejected,conformance.failed],[98,0,0]);
  assert.equal(conformance.cases.length,98);
  assert(!conformance.cases.some(row=>row.status==='parser-rejected'));
  const summary=log.match(/Total tests: (\d+), passed: (\d+), failed: (\d+)\./);
  assert(summary,`${target}: missing test summary`);
  assert.equal(summary[1],summary[2]);assert.equal(summary[3],'0');
  assert(Number(summary[1])>=1771,`${target}: missing test blocks`);
  fs.writeFileSync(`${outputDir}/conformance-${target}.json`,JSON.stringify(conformance,null,2));
  if(target==='js')fs.writeFileSync(`${outputDir}/conformance.json`,JSON.stringify(conformance,null,2));
  const demo=run(moon,['run','src/demo','--target',target],`demo-${target}`);
  assert(demo.includes('committed=false; graphTriples=8'));
  assert(demo.includes('committed=true'));
  rows.push({target,build:'passed',tests:Number(summary[1]),passed:Number(summary[2]),failed:0,w3c:{passed:98,rejected:0,failed:0},consumerDemo:'passed'});
  console.log(`${target}: ${summary[2]}/${summary[1]} MoonBit tests; W3C 98 passed, zero exclusions; consumer demo passed.`);
}
run(process.execPath,['scripts/build.mjs'],'build-js');
for(const name of ['bridge-test','cli-test','oracle','scenarios','consumer-test']) {
  console.log(run(process.execPath,[`scripts/${name}.mjs`],name).trim());
}
const versions={moon:run(moon,['version'],'moon-version').trim(),compiler,core,node:process.version};
const oracle=JSON.parse(fs.readFileSync(`${outputDir}/oracle.json`,'utf8'));
assert.equal(oracle.comparisonCounts.unexpectedFailures,0);
assert.equal(oracle.comparisonCounts.total,284);
assert.equal(oracle.portability.originalCasesCovered,8);
assert.equal(oracle.portability.controlCases,16);
assert.equal(oracle.portability.matchedComparisons,32);
const {coverage,...portability}=oracle.portability;
assert(coverage.every(c=>c.controls.length===2 && c.original.some(row=>row.status==='matched')));
assert(oracle.cases.every(c=>c.semanticExpectationPassed && c.inputGraphsIsomorphic && c.jsonRdfConsistent));
const bridge=JSON.parse(fs.readFileSync('artifacts/bridge-checks.json','utf8'));
const cli=JSON.parse(fs.readFileSync('artifacts/cli-checks.json','utf8'));
fs.writeFileSync(`${outputDir}/verification.json`,JSON.stringify({verifiedAt:new Date().toISOString(),versions,dependencies,backends:rows,bridgeBoundaryChecks:bridge.checks,cliChecks:cli.checks,independentOracle:{engines:oracle.engines,cases:oracle.cases.length,comparisonCounts:oracle.comparisonCounts,portability,projectionSelfTests:oracle.projectionSelfTests},incrementalEquivalenceProposalsPerBackend:2000},null,2));
console.log('Verification evidence saved in audit/2026-10-10/verification.json');
console.log(run(process.execPath,['scripts/source-audit.mjs'],'source-audit').trim());
console.log(run(process.execPath,['scripts/export-evidence.mjs'],'export-evidence').trim());
