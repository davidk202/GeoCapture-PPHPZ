import fs from 'node:fs';
import vm from 'node:vm';
import assert from 'node:assert/strict';
const script=fs.readFileSync('docs/cloud.js','utf8');
const sql=fs.readFileSync('docs/setup/officer-preapproval.sql','utf8');
async function scenario(role,installed=true){
 const url='https://example.supabase.co', key='sb_publishable_example';
 const content={innerHTML:'',querySelectorAll:()=>[]};
 const elements=new Map();
 const calls=[];
 let initialize;
 const c={window:{addEventListener(){},GC_CONNECTION:{url,key}},GeoCatalog:{sectors:['Waste Management'],assets:['Dump site']},content,view:'cloud',document:{addEventListener(){}},localStorage:{getItem:()=>null},sessionStorage:{getItem:()=>JSON.stringify({url,user:{id:'test',email:'test@example.org'},access_token:'test',expires:Date.now()+1000000})},location:{hash:''},URLSearchParams,Date,Blob,console,toast:s=>{throw Error(s)},heading:(s)=>s,esc:s=>String(s).replaceAll('&','&amp;').replaceAll('<','&lt;').replaceAll('>','&gt;').replaceAll('"','&quot;'),$:id=>{if(!content.innerHTML.includes('id="'+id.slice(1)+'"'))return null;if(!elements.has(id))elements.set(id,{});return elements.get(id)},setTimeout:fn=>{initialize=fn},navigator:{onLine:true},fetch:async path=>{
  const endpoint=path.split('/rest/v1/')[1].split('?')[0];calls.push(endpoint);
  const data={'rpc/gc_is_admin':role==='admin','rpc/gc_account_role':role,'rpc/gc_officer_status':'none','rpc/gc_pending_officers':[],'rpc/gc_list_preapproved_officers':[{full_name:'A <B>',email:'a@example.org',verified:true}],gc_projects:[]}[endpoint];
  if(endpoint==='rpc/gc_list_preapproved_officers'&&!installed)return {ok:false,json:async()=>({message:'function missing'})};
  return {ok:true,status:200,text:async()=>JSON.stringify(data)};
 }};
 vm.createContext(c);vm.runInContext(script,c);await initialize();return {html:content.innerHTML,calls};
}
let r=await scenario('admin');
assert(r.html.includes('id="officer-preapprove"'));assert(r.html.includes('A &lt;B&gt;'));assert(r.html.includes('Verified · officer access'));
r=await scenario('admin',false);
assert(r.html.includes('setup/officer-preapproval.sql'));assert(r.html.includes('Project officer approvals'));
for(const role of ['officer','enumerator']){
 r=await scenario(role);
 assert(!r.html.includes('Preapprove project officers'));
 assert(!r.calls.includes('rpc/gc_list_preapproved_officers'));
 if(role==='officer')assert(r.html.includes('Create shared project'));
}
assert(sql.includes('u.id=auth.uid() and u.email_confirmed_at is not null'));
assert(sql.includes('revoke all on public.gc_officer_preapprovals from public,anon,authenticated'));
assert(sql.match(/if not public\.gc_is_admin\(\) then raise exception 'Administrator required'/g).length===4);
assert(sql.includes("status='approved'"));
console.log('PASS: admin-only directory, missing-migration fallback, escaped names, officer and enumerator UI, authorization SQL invariants (static).');
