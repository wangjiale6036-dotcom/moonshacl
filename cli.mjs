#!/usr/bin/env node
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
function readInput(file) {
  const bytes=fs.readFileSync(file);
  try { return new TextDecoder('utf-8',{fatal:true}).decode(bytes); }
  catch { throw new Error('Invalid UTF-8 input: '+file); }
}
const root = path.dirname(fileURLToPath(import.meta.url));
const usage = 'MoonSHACL\n  node cli.mjs --version\n  node cli.mjs audit SHAPES.ttl [DATA.ttl] (includes portability advisories)\n  node cli.mjs validate SHAPES.ttl DATA.ttl [--rdf]\n  node cli.mjs preview SHAPES.ttl DATA.ttl ADD.ttl REMOVE.ttl [--rdf] (never commits)\n  node cli.mjs update SHAPES.ttl DATA.ttl ADD.ttl REMOVE.ttl [--rdf]\n  node cli.mjs preview|update SHAPES.ttl DATA.ttl --steps edits.json\nTransaction options: --guarded enables both protections, --protect-targets refuses departing targets; --nonempty refuses an empty graph; --require-target SHAPE_IRI FOCUS_IRI may be repeated. Each step contains additions and removals Turtle strings.\nOptions: --strict rejects ignored non-Core extensions; --resources MAP.json maps graph IRIs to Turtle file paths (relative to MAP.json). --timezone-minutes N sets the explicit XPath implicit timezone (-840..840). No automatic network fetching.\nUse -- before a filename that begins with a dash.\nExit codes: 0 conforms/committed, 1 nonconforming/rejected update, 2 request/parse/compilation/execution failure.';
const [command,...args] = process.argv.slice(2);
try {
  if (!command || command==='--help' && args.length===0) { console.log(usage); process.exit(0); }
  if (command==='--version' && args.length===0) {
    const metadata = JSON.parse(fs.readFileSync(path.join(root,'package.json'),'utf8'));
    console.log(`MoonSHACL ${metadata.version}`); process.exit(0);
  }
  let rdf=false, strict=false, resourceFile=null, implicitTimezoneMinutes, positionalOnly=false;
  const files=[];
  let stepsFile;
  const policy={};
  const transaction=command==='preview'||command==='update';
  for (let i=0;i<args.length;i++) {
    const arg=args[i];
    if (!positionalOnly && arg==='--') { positionalOnly=true; continue; }
    if (!positionalOnly && transaction && arg==='--steps') {
      if (stepsFile || !args[i+1]) throw new Error('--steps requires one JSON array file');
      stepsFile=args[++i];
    } else if (!positionalOnly && transaction && arg==='--guarded') {
      if(policy.protectTargets || policy.nonempty) throw new Error('Use --guarded once without --protect-targets or --nonempty');
      policy.protectTargets=policy.nonempty=true;
    } else if (!positionalOnly && transaction && ['--protect-targets','--nonempty'].includes(arg)) {
      const key=arg==='--protect-targets'?'protectTargets':'nonempty';
      if (policy[key]) throw new Error(arg+' is supported once');
      policy[key]=true;
    } else if (!positionalOnly && transaction && arg==='--require-target') {
      const shape=args[++i], focus=args[++i];
      if (!shape || !focus) throw new Error('--require-target requires a shape IRI and focus IRI');
      (policy.requiredTargets??=[]).push({shape,focus});
    } else if (!positionalOnly && arg==='--rdf') {
      if (rdf || command==='audit') throw new Error('--rdf is supported once for validate/preview/update');
      rdf=true;
    } else if (!positionalOnly && arg==='--strict') {
      if(strict) throw new Error('--strict is supported once');
      strict=true;
    } else if (!positionalOnly && arg==='--resources') {
      if(resourceFile || !args[i+1]) throw new Error('--resources requires one JSON mapping file');
      resourceFile=args[++i];
    } else if (!positionalOnly && arg==='--timezone-minutes') {
      if(implicitTimezoneMinutes!==undefined || !args[i+1]) throw new Error('--timezone-minutes requires one integer in -840..840');
      if (!/^[+-]?\d+$/.test(args[i+1])) throw new Error('--timezone-minutes requires a decimal integer');
      implicitTimezoneMinutes=Number(args[++i]);
      if(!Number.isInteger(implicitTimezoneMinutes) || Math.abs(implicitTimezoneMinutes)>840) throw new Error('--timezone-minutes requires one integer in -840..840');
    } else if (!positionalOnly && arg.startsWith('-')) {
      throw new Error(`Unknown option: ${arg}`);
    } else files.push(arg);
  }
  const count = stepsFile ? 2 : {audit:files.length===2?2:1,validate:2,preview:4,update:4}[command];
  if (!count || files.length!==count) throw new Error(usage);
  const request = {operation:command, strict, implicitTimezoneMinutes, shapes:readInput(files[0]), shapesBase:pathToFileURL(path.resolve(files[0])).href};
  if(resourceFile) {
    const mapping=JSON.parse(readInput(resourceFile));
    if(!mapping || typeof mapping!=='object' || Array.isArray(mapping)) throw new Error('Resource map must be an object mapping graph IRIs to Turtle file paths');
    request.resources=Object.fromEntries(Object.entries(mapping).map(([iri,file])=>{
      if(typeof file!=='string') throw new Error(`Resource ${iri} requires a file path`);
      return [iri,readInput(path.resolve(path.dirname(resourceFile),file))];
    }));
  }
  if (files.length>=2) { request.data=readInput(files[1]); request.dataBase=pathToFileURL(path.resolve(files[1])).href; }
  if (transaction) {
    request.policy=policy;
    if (stepsFile) {
      request.steps=JSON.parse(readInput(stepsFile));
      if (!Array.isArray(request.steps) || request.steps.length===0) throw new Error('--steps requires a nonempty array');
    } else {
      request.additions=readInput(files[2]);
      request.removals=readInput(files[3]);
    }
  }
  const engine = await import(pathToFileURL(path.join(root,'dist/moonshacl.mjs')));
  const result = JSON.parse(engine.request(JSON.stringify(request)));
  if (rdf && result.reportRdf) {
    if (result.diagnostics?.length || result.blocked?.length) {
      console.error(JSON.stringify({diagnostics:result.diagnostics,blocked:result.blocked}));
    }
    console.log(result.reportRdf);
  } else if (rdf) {
    console.error(JSON.stringify(result,null,2));
  } else console.log(JSON.stringify(result,null,2));
  // Allow stdout to drain when reports are redirected through a pipe.
  if (result.status==='supported') process.exitCode=0;
  else if (result.status==='validated') process.exitCode=result.report.conforms ? 0 : 1;
  else if (result.status==='previewed') process.exitCode=result.canCommit ? 0 : 1;
  else if (result.status==='updated') process.exitCode=result.committed ? 0 : 1;
  else process.exitCode=2;
} catch (error) {
  console.error(JSON.stringify({status:'request-error',message:error.message},null,2));
  process.exitCode=2;
}
