// Only source inputs are persisted. A saved decision, cache or rendered RDF
// from an untrusted file is never installed into the active session.
const format = 'MoonSHACL-Draft/1';
const limit = 2 * 1024 * 1024;
export const fileLimit = 16 * 1024 * 1024;
const bytes = text => new TextEncoder().encode(text);
const validKeys = (obj,keys) => obj && typeof obj==='object' && !Array.isArray(obj) &&
  Object.keys(obj).length===keys.length && keys.every(k=>Object.hasOwn(obj,k));
const validStep = step => validKeys(step,['additions','removals']) &&
  typeof step.additions==='string' && typeof step.removals==='string';
const count = step => bytes(step.additions).length + bytes(step.removals).length;
function validate(input) {
  if (!validKeys(input,['shapes','data','steps','pending','policy']) ||
      typeof input.shapes!=='string' || !input.shapes.trim() || typeof input.data!=='string' ||
      !validKeys(input.policy,['protectTargets','nonempty']) ||
      Object.values(input.policy).some(v=>typeof v!=='boolean') ||
      !Array.isArray(input.steps) || !input.steps.every(validStep) || !validStep(input.pending)) {
    throw new Error('草稿内容格式无效。请使用工作台导出的完整草稿文件。');
  }
  if (bytes(input.shapes).length>limit || bytes(input.data).length>limit ||
      input.steps.length>128 || input.steps.reduce((n,s)=>n+count(s),0)>limit ||
      count(input.pending)>limit) throw new Error('草稿超出 128 步或单组 2 MiB 限制。请先单独导出保存图或步骤。');
}
async function digest(value) {
  if (!globalThis.crypto?.subtle) throw new Error('完整性检查需要本机地址或 HTTPS。');
  const hash=await crypto.subtle.digest('SHA-256',bytes(JSON.stringify(value)));
  return Array.from(new Uint8Array(hash),v=>v.toString(16).padStart(2,'0')).join('');
}
export async function encodeDraft(input) {
  validate(input);
  const record={format,input,sha256:await digest({format,input})};
  const text=JSON.stringify(record);
  if (bytes(text).length>fileLimit) throw new Error('草稿文件超过 16 MiB。');
  return text;
}
export async function decodeDraft(text) {
  if (typeof text!=='string'||bytes(text).length>fileLimit) throw new Error('草稿文件无效或超过 16 MiB。');
  let record;
  try { record=JSON.parse(text); } catch { throw new Error('无法解析草稿 JSON。'); }
  if (!validKeys(record,['format','input','sha256']) || record.format!==format) {
    throw new Error('草稿版本或结构不支持。单独的步骤文件不能恢复完整会话。');
  }
  validate(record.input);
  if (record.sha256!==await digest({format,input:record.input})) throw new Error('草稿 SHA-256 校验失败，文件可能已被修改。');
  return record.input;
}

// One user-controlled slot per origin. The revision check and write happen
// in the same transaction, so a stale tab cannot overwrite or clear a newer save.
function open() {
  return new Promise((resolve,reject)=>{
    const req=indexedDB.open('moonshacl-workbench',1);
    req.onupgradeneeded=()=>req.result.createObjectStore('draft');
    req.onsuccess=()=>resolve(req.result);
    req.onerror=()=>reject(req.error);
    req.onblocked=()=>reject(new Error('请关闭其他工作台页面后重试。'));
  });
}
export async function slot(action,revision,text) {
  const db=await open();
  try {
    return await new Promise((resolve,reject)=>{
      const tx=db.transaction('draft',action==='read'?'readonly':'readwrite');
      const store=tx.objectStore('draft');
      const get=store.get('current');
      let result=null, conflict=false;
      get.onsuccess=()=>{
        result=get.result??null;
        if (action==='read') return;
        if ((result?.revision??null)!==revision) {
          conflict=true;
          tx.abort();
          return;
        }
        if (action==='remove') {
          result=null;
          store.delete('current');
        } else {
          result={revision:crypto.randomUUID(),savedAt:Date.now(),text};
          store.put(result,'current');
        }
      };
      tx.oncomplete=()=>resolve(result);
      tx.onabort=()=>reject(conflict?new Error('另一页面已修改本机副本。请先下载当前草稿，再刷新页面查看新副本。'):
        new Error('浏览器无法写入本机副本。请下载草稿文件。'));
    });
  } finally { db.close(); }
}
