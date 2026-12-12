const $ = id => document.getElementById(id);
const main = document.querySelector('main');
const limit = 2 * 1024 * 1024;
const size = text => new TextEncoder().encode(text).length;
let state = null;
let busy = false;
let presets = [];
const setText = (id, value) => { $(id).textContent = value; };
const policy = () => ({protectTargets:$('protect').checked, nonempty:$('nonempty').checked});
const pending = () => Boolean($('add').value.trim() || $('remove').value.trim());
const clearInputs = () => { $('add').value = ''; $('remove').value = ''; };

function controls() {
  const count = state?.steps.length || 0;
  main.setAttribute('aria-busy', String(busy));
  for (const input of main.querySelectorAll('button,input,textarea')) input.disabled = busy;
  if (busy) return;
  for (const id of ['undo','discard','export-steps']) $(id).disabled = count === 0;
  $('stage').disabled = !pending();
  $('clear').disabled = !pending();
  $('commit').disabled = count === 0 || pending();
  $('load').disabled = $('sample').disabled = Boolean(count || pending());
  setText('hint',pending() ? '当前输入还未加入草稿。请先预检或清空输入。' :
    count ? '提交时会再次校验。改换数据前请提交或丢弃草稿。' : '图仅保存在本页。需要保留时请导出。');
}

async function safely(action) {
  if (busy) return;
  busy = true;
  controls();
  $('error').hidden = true;
  setText('notice','正在本地处理…');
  try {
    await action();
  } catch (error) {
    setText('error',error.message || String(error));
    $('error').hidden = false;
    setText('notice',state ? '操作未完成。下方保留上一次有效结果，已保存图和草稿均未改变。' : '未能导入数据，请检查输入。');
    if (state) {
      $('protect').checked = state.policy.protectTargets;
      $('nonempty').checked = state.policy.nonempty;
    }
  } finally {
    busy = false;
    controls();
  }
}

// An isolated worker for each review gives a failed or timed-out request no
// opportunity to replace a later response. Only complete results enter state.
function request(payload) {
  return new Promise((resolve,reject) => {
    const worker = new Worker('./worker.js',{type:'module'});
    const timer = setTimeout(()=>finish(new Error('计算超过 30 秒，请缩小输入后重试。')),30000);
    function finish(error,result) {
      clearTimeout(timer);
      worker.terminate();
      if (error) reject(error);
      else resolve(result);
    }
    worker.onerror = e => finish(new Error(e.message || '无法启动本地校验引擎。'));
    worker.onmessageerror = () => finish(new Error('无法读取引擎响应。'));
    worker.onmessage = ({data}) => {
      if (data.ready) worker.postMessage({id:1,payload});
      else if (data.id===1) finish(data.error && new Error(data.error),data.result);
    };
  });
}

function displayTerm(term) {
  if (!term) return '';
  if (term.termType==='BlankNode') return '_:'+term.value;
  if (term.termType==='Literal') return JSON.stringify(term.value)+(term.language?'@'+term.language:'^^<'+term.datatype+'>');
  return term.value;
}

function render(message) {
  const {result,steps} = state;
  const {report,diff,blocked,impact} = result;
  $('workspace').hidden = false;
  setText('notice',message);
  setText('count',steps.length+' 步');
  setText('source-summary','已保存 '+result.graphTriples+' 条陈述');
  setText('outcome',result.committed?'已提交':result.status==='updated'?'已拒绝':steps.length?'仅预检':'已校验');
  setText('summary','Core '+(report.conforms?'通过':'未通过')+' · 原图 '+result.before.results.length+' 项 → 候选图 '+report.results.length+' 项');
  const labels={'empty-graph':'禁止空图','target-lost':'目标已退出','missing-required-target':'缺少指定目标'};
  $('blocked').hidden = !blocked.length;
  setText('blocked',blocked.length?'提交保护已阻止更新\n'+blocked.map(b=>
    [labels[b.code],displayTerm(b.focusNode),displayTerm(b.rootShape)].filter(Boolean).join(' · ')).join('\n'):'');
  const left = impact.tasks.filter(t=>t.decision==='left').length;
  const empty = left===impact.tasks.length;
  setText('info',(empty?'注意，候选图没有匹配的校验目标。请核对类型和 IRI。':'')+'净新增 '+impact.additions.length+' 条，删除 '+impact.removals.length+' 条。复验 '+report.work.checked+' 个目标，复用 '+report.work.reused+' 个，退出 '+left+' 个。'+(left?'目标退出也可能让问题消失，请核对已退出的目标。':''));
  $('findings').replaceChildren();
  for (const [key,label] of [['added','新增'],['persistent','仍存在'],['resolved','已修复']]) {
    setText(key,diff[key].length);
    for (const r of diff[key].slice(0,50)) {
      const item = document.createElement('article');
      item.className = key;
      const head = document.createElement('b');
      head.textContent = label+' · '+r.sourceConstraintComponent.split('#').pop();
      item.append(head, [displayTerm(r.focusNode),r.resultPath?.predicate ||
        (r.resultPath && JSON.stringify(r.resultPath)),displayTerm(r.value),
        ...r.resultMessage.map(displayTerm)].filter(Boolean).join('\n'));
      $('findings').append(item);
    }
    if (diff[key].length>50) $('findings').append(label+'仅显示前 50 项，完整内容见报告。');
  }
  $('steps').replaceChildren();
  for (const step of steps) {
    const li = document.createElement('li');
    const details = document.createElement('details');
    const summary = document.createElement('summary');
    summary.textContent = [step.removals.trim()&&'删除',step.additions.trim()&&'新增'].filter(Boolean).join(' + ');
    const pre = document.createElement('pre');
    pre.textContent = [step.removals,step.additions].filter(Boolean).join('\n');
    details.append(summary,pre);
    li.append(details);
    $('steps').append(li);
  }
  setText('saved',state.saved);
  setText('candidate',result.candidateRdf);
  setText('response',JSON.stringify(result,null,2));
}

async function review(source,steps,commit=false) {
  const options = policy();
  if (steps.length>128 || steps.reduce((sum,s)=>sum+size(s.additions)+size(s.removals),0)>limit) {
    throw new Error('每份浏览器草稿最多 128 步，合计 2 MiB。');
  }
  const result = await request({operation:commit?'update':'preview',shapes:source.shapes,
    data:source.data,strict:true,steps,policy:options});
  if (result?.status!==(commit?'updated':'previewed')) {
    const problems = result?.problems?.map(p=>p.predicate+' · '+p.message).join('\n');
    throw new Error((result?.status || '引擎错误')+' · '+(result?.message || problems || '未获得有效报告'));
  }
  // Re-parsing a document may rename blank nodes. A rejected proposal or
  // preview must never change the bytes previously offered for download.
  return {shapes:source.shapes,data:result.committed?result.graphRdf:source.data,
    saved:result.committed?result.graphRdf:(source.saved??result.graphRdf),
    result,steps:result.committed?[]:steps,policy:options};
}

async function load(shapes,data,urls=[]) {
  if (!shapes.trim()) throw new Error('请提供 SHACL 规则。');
  if (size(shapes)>limit || size(data)>limit) throw new Error('单份输入不能超过 2 MiB。');
  const next = await review({shapes,data},[]);
  state = next;
  presets = urls;
  $('shapes').value = shapes;
  $('data').value = data;
  $('source').open = false;
  $('presets').hidden = !urls.length;
  clearInputs();
  render('已载入本地副本。导入面板保留原始文本，重新导入会重置已保存图。');
}
async function edit(steps,commit=false) {
  const next = await review(state,steps,commit);
  state = next;
  if (commit) clearInputs();
  render(commit?(next.result.committed?'提交成功。可导出已保存图并重新校验。':'更新被拒绝，完整草稿仍可继续修复。'):
    '预检完成，已保存图保持不变。');
}
function download(name,text,type) {
  const url = URL.createObjectURL(new Blob([text],{type}));
  const link = document.createElement('a');
  link.href=url;
  link.download=name;
  document.body.append(link);
  link.click();
  link.remove();
  setTimeout(()=>URL.revokeObjectURL(url),1000);
}
for (const [id,dest] of [['shape-file','shapes'],['data-file','data']]) {
  $(id).onchange = () => safely(async()=>{
    const file = $(id).files[0];
    if (!file) return;
    try {
      if (file.size>limit) throw new Error('文件超过 2 MiB。');
      const bytes = await file.arrayBuffer();
      let text;
      try { text = new TextDecoder('utf-8',{fatal:true}).decode(bytes); }
      catch { throw new Error('文件必须使用有效的 UTF-8 编码。'); }
      $(dest).value = text;
      setText('notice','已读入 '+file.name+'。请点击“导入并校验”应用本次输入。');
    } finally { $(id).value=''; }
  });
}
$('load').onclick = ()=>safely(()=>load($('shapes').value,$('data').value));
$('sample').onclick = ()=>safely(async()=>{
  const {catalogue} = await (await fetch('./demo-data.json')).json();
  const urls = catalogue.data.split(/\r?\n/).filter(line=>line.includes('#accessURL>'));
  if (urls.length<3) throw new Error('目录样本不完整。');
  await load(catalogue.shapes,catalogue.data.replace(urls[0],'').replace(urls[1],''),urls);
});
for (const id of ['first','second','swap']) {
  $(id).onclick = ()=>{
    $('add').value = presets[id==='second'?1:0];
    $('remove').value = id==='swap'?presets[2]:'';
    controls();
  };
}
$('add').oninput = $('remove').oninput = controls;
$('clear').onclick = ()=>{ clearInputs(); controls(); };
$('stage').onclick = ()=>safely(async()=>{
  const step={additions:$('add').value,removals:$('remove').value};
  await edit([...state.steps,step]);
  clearInputs();
});
$('undo').onclick = ()=>safely(()=>edit(state.steps.slice(0,-1)));
$('discard').onclick = ()=>safely(()=>edit([]));
$('commit').onclick = ()=>safely(()=>edit(state.steps,true));
$('protect').onchange = $('nonempty').onchange = ()=>safely(()=>edit(state.steps));
$('export-saved').onclick = ()=>download('saved.nt',state.saved,'application/n-triples');
$('export-report').onclick = ()=>download('review.json',$('response').textContent,'application/json');
$('export-steps').onclick = ()=>download('steps.json',JSON.stringify(state.steps,null,2),'application/json');
controls();
