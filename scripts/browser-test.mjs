import assert from 'node:assert/strict';
import {spawn} from 'node:child_process';
import fs from 'node:fs/promises';
import {chromium} from 'playwright-core';
import {request} from '../dist/demo/moonshacl.mjs';

const demo = JSON.parse(await fs.readFile('dist/demo/demo-data.json','utf8'));
const readback = (shapes, data) => JSON.parse(request(JSON.stringify({shapes, data}))).report.conforms;
const build = JSON.parse(await fs.readFile('dist/demo/build-info.json','utf8'));
await fs.mkdir('artifacts', {recursive:true});
const savedReport = 'artifacts/browser-checks.json';
const server = spawn(process.execPath, ['scripts/serve-demo.mjs'], {
  env: {...process.env, DEMO_PORT: '0'},
  stdio: ['ignore', 'pipe', 'pipe'],
});
const checks = [];
const errors = [];
let browser;
try {
  const base = await new Promise((resolve, reject) => {
    const timeout = setTimeout(() => reject(new Error('Local server timeout')), 10000);
    server.stdout.on('data', chunk => {
      const url = String(chunk).match(/http:\/\/127\.0\.0\.1:\d+/);
      if (url) { clearTimeout(timeout); resolve(url[0]); }
    });
    server.once('error', error => { clearTimeout(timeout); reject(error); });
    server.once('exit', (code) => { clearTimeout(timeout); reject(new Error('Server exit ' + code)); });
    server.stderr.on('data', chunk => process.stderr.write(chunk));
  });
  browser = await chromium.launch(process.env.CHROME_PATH
    ? {executablePath:process.env.CHROME_PATH, headless:true}
    : {channel:'chrome', headless:true});
  const page = await browser.newPage({viewport: {width: 1366, height: 960}, acceptDownloads: true});
  page.setDefaultTimeout(12000);
  page.on('pageerror', error => errors.push(error.message));
  page.on('response', response => {
    if (response.status() >= 400) errors.push(response.status() + ' ' + response.url());
  });
  const workers = [];
  page.on('worker', w => workers.push(w.url()));
  await page.route('**/*', route => new URL(route.request().url()).origin === base ? route.continue() : route.abort());
  const settled = () => page.locator('#result-panel[aria-busy="false"]').waitFor({state:'visible'});
  const report = async () => {
    await settled();
    const text = await page.locator('#raw-json').textContent();
    assert(text.startsWith('{'), text);
    return JSON.parse(text);
  };
  const click = async selector => {
    await page.locator(selector).click();
    return report();
  };
  const download = async selector => {
    const [file] = await Promise.all([page.waitForEvent('download'), page.locator(selector).click()]);
    assert.equal(await file.failure(), null);
    return fs.readFile(await file.path(), 'utf8');
  };
  const first = await page.goto(base);
  assert.equal(first.status(), 200);
  const initial = await report();
  assert.equal(initial.status, 'validated');
  assert.equal(initial.report.conforms, true);
  assert(workers.some(url => url === base + '/worker.js'), 'MoonBit worker never started');
  const originalGraph = await page.locator('#raw-data').textContent();
  assert.match(originalGraph, /"Acme"/);
  checks.push('Web Worker starts from the standalone demo and validates the people graph');
  const rejected = await click('#remove-button');
  assert.equal(rejected.committed, false);
  assert.equal(rejected.graphRdf, originalGraph);
  assert.deepEqual(rejected.report.work, {checked:2,reused:1});
  assert.equal(rejected.impact.tasks.filter(t => t.decision === 'rechecked').length,2);
  assert.equal(await page.locator('#impact-tasks li').count(),3);
  assert.match(await page.locator('#impact').textContent(),/ex:acme → ex:name/);
  assert.match(await page.locator('#impact').textContent(),/复用结果 · ex:carol/);
  assert.equal(readback(demo.people.shapes,rejected.candidateRdf),false);
  assert.deepEqual(rejected.report.results.map(r => r.focusNode.value).sort(), ['https://example.org/alice','https://example.org/bob']);
  assert.equal(await page.locator('#view-proposal').getAttribute('aria-pressed'), 'true');
  assert.match(await page.locator('#people-graph').textContent(), /名称缺失/);
  await page.locator('#view-current').click();
  assert.equal(await page.locator('#view-current').getAttribute('aria-pressed'), 'true');
  assert.equal(await page.locator('#raw-data').textContent(), originalGraph);
  checks.push('Shared-name deletion rejects and distinguishes proposal and saved graph');
  await page.locator('#company-name').fill('Acme "北区" <RDF>');
  const preview = await click('#preview-button');
  assert.equal(preview.status,'previewed');
  assert.equal(preview.report.conforms,true);
  assert.equal(preview.committed,false);
  assert.equal(await download('#export-graph'),originalGraph);
  assert.notEqual(preview.candidateRdf,originalGraph);
  assert.match(await page.locator('#result-title').textContent(),/尚未提交/);
  checks.push('Preview shows dependencies and the proposed graph without changing the exported graph');
  const updated = await click('#repair-button');
  assert.equal(updated.committed, true);
  assert.equal(updated.graphRdf,preview.candidateRdf);
  assert.equal(readback(demo.people.shapes,updated.graphRdf),true);
  assert.match(updated.graphRdf, /Acme \\"北区\\" <RDF>/);
  assert.equal(await download('#export-graph'), updated.graphRdf);
  assert.deepEqual(JSON.parse(await download('#export-report')), updated);
  checks.push('Atomic rename with quotes and non-ASCII text commits; downloads match worker response');
  const again = await click('#remove-button');
  assert.equal(again.committed, false);
  assert.equal(again.graphRdf, updated.graphRdf);
  checks.push('Second deletion uses the latest saved graph and rolls back');
  const reset = await click('#reset-button');
  assert.equal(reset.report.conforms,true);
  assert.equal(await page.locator('#raw-data').textContent(), originalGraph);
  await page.setViewportSize({width: 390, height: 844});
  await page.locator('#people-graph[data-compact="true"]').waitFor();
  assert.equal(await page.locator('#impact').isVisible(),false);
  assert(await page.locator('#graph-stage').evaluate(node => node.clientWidth < 520));
  checks.push('Reset returns the initial graph and compact mode renders at 390px');
  const catalogue = await click('#tab-catalogue');
  assert.equal(catalogue.report.conforms,true);
  const context = await page.locator('#catalogue-context').textContent();
  for (const expected of ['341', '31', '26', '20', 'CC0']) assert(context.includes(expected), expected + ' absent in catalogue provenance');
  const imported = await page.locator('#raw-data').textContent();
  const catalogReject = await click('#remove-button');
  assert.equal(catalogReject.committed,false);
  assert.equal(catalogReject.report.results.length,2);
  assert.equal(catalogReject.graphRdf,imported);
  const catalogPreview = await click('#preview-button');
  assert.equal(catalogPreview.committed,false);
  assert.equal(catalogPreview.graphRdf,imported);
  assert.equal(catalogPreview.report.conforms,true);
  assert(await page.locator('#impact').isVisible());
  assert(await page.evaluate(() => document.documentElement.scrollWidth <= window.innerWidth));
  checks.push('Catalogue preview preserves the imported graph and the impact view fits the mobile viewport');
  const catalogRepair = await click('#repair-button');
  assert.equal(catalogRepair.committed,true);
  assert.notEqual(catalogRepair.graphRdf,imported);
  assert.equal(catalogRepair.graphRdf,catalogPreview.candidateRdf);
  assert.equal(readback(demo.catalogue.shapes,catalogRepair.graphRdf),true);
  assert.equal(await download('#export-graph'),catalogRepair.graphRdf);
  assert.equal((await click('#remove-button')).graphRdf, catalogRepair.graphRdf);
  checks.push('Real catalogue shows provenance, rejects deletion, repairs and exports the committed graph');
  await page.locator('#performance-round2').waitFor({state:'visible'});
  assert.match(await page.locator('#performance-round2').textContent(), /11\.97.*9\.76.*67\.10.*53\.19/s);
  assert.match(await page.locator('#performance-summary').textContent(), /0\.97.*3\.00.*1\/12/);
  const [measurement] = await Promise.all([
    page.waitForEvent('download'),
    page.locator('a[href="./PERFORMANCE-CONFIRMATION.zh-CN.md"]').click(),
  ]);
  assert.match(await fs.readFile(await measurement.path(), 'utf8'), /独立复测/);
  checks.push('Performance view renders formal measurements and serves the independent rerun report');
  assert.deepEqual(errors, []);
  await fs.writeFile(savedReport, JSON.stringify({verifiedAt:new Date().toISOString(), browser:browser.version(), engineSha256:build.engineSha256, version:build.engineVersion, checks, passed:checks.length, failed:0},null,2)+'\n');
  console.log(JSON.stringify({browser: browser.version(), passed: checks.length, checks}));
} catch (e) {
  await browser?.contexts()[0]?.pages()[0]?.screenshot({path:'artifacts/browser-failure.png',fullPage:true}).catch(()=>{});
  console.error('Browser checks reached:', checks);
  console.error('Browser errors:', errors);
  throw e;
} finally {
  await browser?.close();
  server.kill();
}
