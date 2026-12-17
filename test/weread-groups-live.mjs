// Run with Node 22.13+ beside an isolated weread-omni 0.1.2 install.
// node weread-groups-live.mjs --test-empty-group
// --test-one-book requires a local choice of one unpinned, public, ungrouped ebook.
// --test-batch --timestamp-id uses three books and two temporary groups.
import { createInterface } from 'node:readline/promises';
import { randomBytes } from 'node:crypto';
import { createRequire } from 'node:module';
import { writeFileSync } from 'node:fs';
import { createEinkClient, einkProfile } from 'weread-omni';

const batch = process.argv.includes('--test-batch');
const oneBook = process.argv.includes('--test-one-book');
if ([batch,oneBook,process.argv.includes('--test-empty-group')].filter(Boolean).length!==1 ||
    (batch && !process.argv.includes('--timestamp-id')) || !process.stdout.isTTY) {
  throw new Error('Choose one explicit test mode in a local terminal.');
}

const qr = createRequire(import.meta.resolve('weread-omni'))('qrcode-terminal');
const client = createEinkClient({ onCredentials: () => undefined });
const name = 'Olib验证' + randomBytes(4).toString('hex');
const renamed = name + '改';
const report = { name, steps: [] };
const record = (step, value) => {
  report.steps.push({ step, value });
  console.log(step, value);
  writeFileSync('group-result.json', JSON.stringify(report, null, 2));
};

const sleep = ms => new Promise(resolve => setTimeout(resolve, ms));
const groups = shelf => (shelf.archive ?? []).filter(group => !Number(group.removed));
const sameId = (a,b) => String(a) === String(b);
const empty = group => ['bookIds','lectureBookIds','albumIds'].every(
  key => group[key] == null || Array.isArray(group[key]) && group[key].length === 0
);
const signature = shelf => JSON.stringify({
  books: shelf.books.map(b => String(b.bookId)).sort(),
  groups: groups(shelf).map(g => JSON.stringify([
    g.archiveId, g.name, [...(g.bookIds ?? [])].sort(),
    [...(g.lectureBookIds ?? [])].sort(), [...(g.albumIds ?? [])].sort()
  ])).sort()
});
async function readUntil(predicate) {
  for (const delay of [400, 1000, 2200, 3500]) {
    await sleep(delay);
    const snapshot = await client.shelf.sync();
    if (predicate(snapshot)) return snapshot;
  }
  throw new Error('Read-back did not match');
}
async function post(step, path, body) {
  const response = await client.mobile.call('POST',path,{body,idempotent:false});
  record(step,{status:response.status, succ:[0,1,true,false].includes(response.body?.succ)?response.body.succ:undefined, fields:Object.keys(response.body ?? {}).filter(
    key => ['archiveId','succ','success','errCode','synckey'].includes(key)
  )});
}
function failure(step,error){
  record(step,{kind:error.name,code:typeof error.code==='number'?error.code:undefined,
    status:typeof error.status==='number'?error.status:undefined});
  process.exitCode=1;
}
function eligible(shelf){
  const grouped = new Set(groups(shelf).flatMap(group=>group.bookIds??[]).map(String));
  return shelf.books.filter(b=>/^\d+$/.test(b.bookId) && b.secret===0 &&
    !Number(b.isTop) && !grouped.has(String(b.bookId)) && b.title);
}
async function choose(shelf){
  const candidates=eligible(shelf);
  const rl=createInterface({input:process.stdin,output:process.stdout});
  try {
    candidates.forEach((b,index)=>console.log(index+1,String(b.title).replace(/[\p{Cc}\p{Cf}]/gu,'').slice(0,50)));
    const input=await rl.question(batch
      ? '请选择三本确定未置顶的书，输入三个序号（空格分隔），直接回车取消：'
      : '请选择一本确定未置顶的书，输入序号并回车，直接回车取消：');
    const ids=input.trim().split(/[\s,，]+/).map(n=>candidates[Number(n)-1]?.bookId);
    if(ids.length!==(batch?3:1) || ids.some(id=>!id) || new Set(ids).size!==ids.length) {
      throw new Error('Cancelled');
    }
    return ids;
  } finally {
    rl.close();
    console.clear();
  }
}
async function testBatch(before, ids, id) {
  const [x,y,z]=ids;
  const a={archiveId:id,name:name+'A'};
  const b={archiveId:id-1,name:name+'B'};
  const find=(s,g)=>groups(s).find(v=>sameId(v.archiveId,g.archiveId));
  const safe=(v,g)=>v.name===g.name && empty({...v,bookIds:[]}) &&
    (v.bookIds??[]).every(i=>ids.some(j=>sameId(i,j)));
  const matches=(s,g,books)=>{
    const v=find(s,g);
    return !v ? books.length===0 : safe(v,g) && (v.bookIds??[]).length===books.length &&
      books.every(i=>v.bookIds.some(j=>sameId(i,j)));
  };
  const unchanged=s=>signature({...s,archive:groups(s).filter(v=>
    ![a,b].some(g=>sameId(v.archiveId,g.archiveId)))})===signature(before);
  const check=(left,right)=>readUntil(s=>unchanged(s)&&matches(s,a,left)&&matches(s,b,right));
  const save=(step,g,bookIds)=>post(step,'/shelf/archive',{
    ...g,bookIds,lectureBookIds:[],albumIds:[]
  });
  if([a,b].some(g=>[...before.archive,...(before.removedArchive??[])].some(
    v=>sameId(v?.archiveId??v,g.archiveId)||v.name===g.name)))throw new Error('Conflict');
  try {
    await save('createPair',a,[x,y]);
    await check([x,y],[]);
    await save('createSingle',b,[z]);
    await check([x,y],[z]);
    record('bothGroupsVerified',true);
    await save('moveOneToB',b,[x]);
    const moved=await readUntil(s=>unchanged(s)&&matches(s,a,[y])&&
      (matches(s,b,[x,z])||matches(s,b,[x])));
    const merge=matches(moved,b,[x,z]);
    record('targetRetainsExistingMembers',merge);
    if(!merge) {
      await save('includeOriginalMember',b,[x,z]);
      await check([y],[x,z]);
    }
    record('crossGroupVerified',true);
    await save('movePairToA',a,merge?[x,z]:[x,y,z]);
    const result=await check([x,y,z],[]);
    record('batchCrossGroupVerified',true);
    record('emptySourceRetained',!!find(result,b));
  } catch(error) {
    failure('batchOrReadbackFailed',error);
  } finally {
    for(const g of [b,a]){
      try {
        const target=find(await client.shelf.sync(),g);
        if(!target)continue;
        if(!safe(target,g))throw new Error('Unexpected members');
        await post('cleanup'+g.name.slice(-1),'/shelf/deleteArchive',{
          archiveId:target.archiveId,removeBooks:0
        });
      } catch(error) {
        failure('cleanupFailed',error);
      }
    }
    await readUntil(s=>signature(s)===signature(before));
    record('baselineRestored',true);
  }
}
async function run() {
  console.log(batch?'Olib / WeRead - scan, then choose THREE unpinned books locally.':
    oneBook?'Olib / WeRead - scan, then choose ONE unpinned book locally.':'Olib / WeRead - scan to test a temporary empty group. No books will be moved.');
  await client.login({
    deviceId:einkProfile().newDeviceId(),
    onQr:url=>qr.generate(url,{small:true}),
    onStatus:status=>console.log(status)
  });
  const bookIds=oneBook||batch?await choose(await client.shelf.sync()):[];
  const before=await client.shelf.sync();
  if(bookIds.some(id=>!eligible(before).some(b=>b.bookId===id))){
    throw new Error('Book no longer eligible');
  }
  const matches = g=>!oneBook?empty(g):
    g.bookIds?.length===1 && sameId(g.bookIds[0],bookIds[0]) && empty({...g,bookIds:[]});
  if(!Array.isArray(before.archive) || before.archive.some(g=>[name,renamed].includes(g.name))) {
    throw new Error('Missing baseline or name conflict');
  }
  record('baseline',{books:before.books.length,activeGroups:groups(before).length,
    removed:before.archive.length-groups(before).length,
    idTypes:[...new Set(before.archive.map(g=>typeof g.archiveId))]});
  const newGroups = shelf => groups(shelf).filter(g=>
    [name,renamed].includes(g.name) && g.archiveId != null &&
    !['','0','1'].includes(String(g.archiveId)) &&
    !before.archive.some(old=>sameId(old.archiveId,g.archiveId)));
  const write = (step,id,title)=>post(step,'/shelf/archive',{
    archiveId:id,name:title,bookIds,lectureBookIds:[],albumIds:[]
  });
  // Test a client-supplied ID separately from the server-assigned (0) variant.
  const requestedId=process.argv.includes('--timestamp-id') ? Math.floor(Date.now()/1000)-90 : 0;
  if(requestedId && [...before.archive,...(before.removedArchive??[])].some(
    old=>sameId(old?.archiveId??old,requestedId)))throw new Error('Group ID conflict');
  record('idMode',requestedId?'timestamp':'zero');
  if(batch)return testBatch(before,bookIds,requestedId);
  let createdId;
  try {
    await write('create',requestedId,name);
    const created=await readUntil(s=>newGroups(s).length===1);
    const [group]=newGroups(created);
    record('returnedRequestedId',sameId(group.archiveId,requestedId));
    if(!matches(group) || group.name!==name)throw new Error('Unexpected new group');
    createdId=group.archiveId;
    record(oneBook?'createdWithSelectedBook':'createdEmpty',true);
    await write('rename',createdId,renamed);
    await readUntil(s=>newGroups(s).some(g=>sameId(g.archiveId,createdId)&&g.name===renamed&&matches(g)));
    record('renamedSameGroup',true);
  } catch(error) {
    failure('writeOrReadbackFailed',error);
  } finally {
    // Re-read even after an ambiguous write. Do not retry writes or delete by name alone.
    const latest=await client.shelf.sync();
    const candidates=newGroups(latest);
    record('temporaryGroupsFound',candidates.length);
    if(candidates.length===1){
      const [target]=candidates;
      if((empty(target) || matches(target)) && (createdId==null || sameId(target.archiveId,createdId))){
        await post('cleanup','/shelf/deleteArchive',{archiveId:target.archiveId,removeBooks:0});
      } else {
        record('cleanupSkipped',true);
      }
    }
    const restored=await readUntil(s=>signature(s)===signature(before));
    record('baselineRestored',signature(restored)===signature(before));
  }
}
run().catch(error=>failure('stopped',error));
