// Assemble a facing's body, both lighting masks and four shadows into one
// short strip. Entering an action loads only the frames the camera can use.
const fs=require('node:fs'),path=require('node:path'),crypto=require('node:crypto');
const root=path.resolve(__dirname,'../..'),sharp=require(path.join(root,'build/retina/npm/node_modules/sharp'));
const atelier=path.join(root,'local/atelier'),gallery=path.join(atelier,'library');
const file=path.join(gallery,'index.json'),index=JSON.parse(fs.readFileSync(file));
const state=path.join(atelier,'rig-state.json'),old=fs.existsSync(state)?JSON.parse(fs.readFileSync(state)):{};
const version=crypto.createHash('sha256').update(fs.readFileSync(__filename)).digest('hex');
const counts=require('../../expedition/motion_frames.json'),slots=6,cache={},jobs=[];
const actions={people:['idle','walk','run','greet','toss','mend','dodge','hurt','command'],mon:['idle','walk','run','strike','beam','burst','hurt','greet','dodge']};
for(const group of Object.keys(actions))for(const [id,e] of Object.entries(index[group])){
  const dir=path.join(gallery,'rig',group,id);fs.mkdirSync(dir,{recursive:true});
  for(const clip of actions[group])jobs.push({group,id,e,dir,clip});
}
function blit(src,x,y,w,h,dst,stride,dx,dy){
  for(let row=0;row<h;row++){
    const first=4*((row+y)*src.info.width+x);
    src.data.copy(dst,4*((dy+row)*stride+dx),first,first+4*w);
  }
}
async function bake({group,id,e,dir,clip}){
  const leaf=group+'/'+id+(clip==='idle'?'':'-'+clip)+'.png',n=counts[clip],rows=group==='mon'?4:3;
  const pathFor=(d,page)=>path.join(dir,clip+'-'+d+'-'+page+'.png');
  const inputs=['','light','shadow'].map(prefix=>fs.readFileSync(path.join(gallery,prefix,leaf)));
  const sum=crypto.createHash('sha256');for(const bytes of inputs)sum.update(bytes);
  cache[leaf]=sum.digest('hex');
  if(old.version===version&&old.files[leaf]===cache[leaf]&&fs.existsSync(pathFor(rows-1,Math.floor((n-1)/slots))))return;
  const [body,light,shadow]=await Promise.all(inputs.map(bytes=>sharp(bytes).ensureAlpha().raw().toBuffer({resolveWithObject:true})));
  const {w,h}=e,sw=shadow.info.width/n,sh=shadow.info.height/(4*rows);
  if(body.info.width!==n*w||sw>w)throw Error('Bad animation grid '+leaf);
  for(let d=0;d<rows;d++)for(let first=0;first<n;first+=slots){
    const used=Math.min(slots,n-first),width=w*used,height=h+h/2+sh*4;
    const raw=Buffer.alloc(4*width*height);
    blit(body,first*w,d*h,width,h,raw,width,0,0);
    for(let sign=0;sign<2;sign++)blit(light,(first+sign*n)*w/2,d*h/2,width/2,h/2,raw,width,sign*width/2,h);
    for(let v=0;v<4;v++)blit(shadow,first*sw,(v*rows+d)*sh,used*sw,sh,raw,width,0,h+h/2+v*sh);
    await sharp(raw,{raw:{width,height,channels:4}}).png({compressionLevel:3}).toFile(pathFor(d,first/slots));
  }
}
(async()=>{
  let next=0;
  async function worker(){while(next<jobs.length)await bake(jobs[next++]);}
  await Promise.all([worker(),worker(),worker()]);
  index.page_frames=slots;fs.writeFileSync(file+'.tmp',JSON.stringify(index));fs.renameSync(file+'.tmp',file);
  fs.writeFileSync(state+'.tmp',JSON.stringify({version,files:cache}));fs.renameSync(state+'.tmp',state);
  console.log('Packaged directional texture pages for '+jobs.length+' clips.');
})().catch(e=>{console.error(e);process.exitCode=1;});
