import {spawnSync} from 'node:child_process';
import fs from 'node:fs';
import assert from 'node:assert/strict';

// Runs unchanged in a source zip, a clean clone and CI. The registry consumer
// is deliberately separate so this command can also check an unreleased tree.
const steps=[
  ['scripts/verify.mjs'],
  ['examples/review.mjs'],
  ['examples/core-roadmap/verify.mjs','--require-core'],
  ['scripts/real-data.mjs'],
  ['scripts/build-demo.mjs','--skip-engine'],
  ['scripts/demo-test.mjs'],
  ['scripts/browser-test.mjs'],
  ['scripts/benchmark.mjs','--smoke'],
];
let roadmap;
for (const args of steps) {
  console.log(`\n> node ${args.join(' ')}`);
  const capture = args.includes('--require-core');
  const result=spawnSync(process.execPath,args,{stdio:capture?['inherit','pipe','inherit']:'inherit',encoding:'utf8'});
  if(result.error)throw result.error;
  if(result.status!==0)process.exit(result.status??2);
  if(capture) {
    roadmap=JSON.parse(result.stdout);
    assert.equal(roadmap.matchedCases,10);
    assert(roadmap.requireCore && roadmap.rows.every(row=>row.currentStatus==='validated'));
    console.log('10/10 Core example cases passed.');
  }
}
const read=file=>JSON.parse(fs.readFileSync(file,'utf8'));
const evidence=read('artifacts/evidence/verification.json');
const browser=read('artifacts/browser-checks.json');
const demo=read('artifacts/demo-checks.json');
assert.equal(browser.engineSha256,demo.engineSha256);
assert.equal(browser.version,read('package.json').version);
assert(browser.passed>=14 && browser.failed===0);
assert(evidence.cliChecks>=42 && evidence.bridgeBoundaryChecks>=101);
const real=read('artifacts/real-data.json');
const smoke=read('artifacts/benchmark-smoke.json');
assert(real.passed===real.checks && real.failed===0 && real.passed>=41);
assert.equal(smoke.scenarios.length,2);
const report={
  version:read('package.json').version,
  ...evidence,
  code:read('artifacts/source-audit.json').totals,
  roadmap,
  catalogue:{passed:real.passed,failed:real.failed,counts:real.counts,outputGraphSha256:real.outputGraphSha256},
  benchmarkSmoke:smoke.scenarios.map(row=>row.name),
  demo, browser,
  commands:steps.map(args=>({command:'node '+args.join(' '),exit:0})),
};
fs.writeFileSync('artifacts/acceptance-summary.json',JSON.stringify(report,null,2)+'\n');
console.log('Acceptance passed. See artifacts/acceptance-summary.json');
