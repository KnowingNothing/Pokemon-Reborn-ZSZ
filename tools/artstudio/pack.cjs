// Package the field cast, facial close-ups and registered animation artwork.
const fs=require('node:fs'), path=require('node:path');
const root=path.resolve(__dirname,'../..'), work=path.join(root,'local/atelier'), sheet=path.join(root,'expedition/illustrations');
const sharp=require(path.join(root,'build/retina/npm/node_modules/sharp'));
const out=path.join(work,'library');
const spec=require('./species.json'), cast=require('./cast.json').characters, tv=require('./animation.json');
const exists=fs.existsSync,join=path.join;
const actorMotion=require('./actor-motion.cjs');
const layouts=require('./tv_sheets.json');
const turnarounds=new Map(), sheetCache=new Map();
for(const [key,rows] of Object.entries(layouts))rows.forEach((id,row)=>turnarounds.set(id,{key,row,total:rows.length}));
async function drawnRow(id) {
  const {key,row,total}=turnarounds.get(id),file=join(sheet,'tv','sheet-'+key+'.png');
  if(!sheetCache.has(key))sheetCache.set(key,await sheetRegions(file,total));
  const boxes=sheetCache.get(key)[row];
  return Promise.all(boxes.map(box=>sharp(file).extract(box).png().toBuffer()));
}
// Locate figures by their alpha components rather than cutting hair, hands or
// boots at an approximate grid line. Row and column order encode identity.
async function sheetRegions(file,rows,columns=4) {
  const {data,info}=await sharp(file).ensureAlpha().raw().toBuffer({resolveWithObject:true});
  const {width:w,height:h}=info,seen=new Uint8Array(w*h),queue=new Int32Array(w*h),parts=[];
  for(let n=0;n<w*h;n++){
    if(seen[n]||data[n*4+3]<48)continue;
    let i=0,count=1,l=w,t=h,r=0,b=0;queue[0]=n;seen[n]=1;
    while(i<count){
      const v=queue[i++],x=v%w,y=Math.floor(v/w);
      l=Math.min(l,x);r=Math.max(r,x);t=Math.min(t,y);b=Math.max(b,y);
      for(const k of [x>0?v-1:-1,x<w-1?v+1:-1,v-w,v+w]){
        if(k<0||k>=w*h||seen[k]||data[k*4+3]<48)continue;seen[k]=1;queue[count++]=k;
      }
    }
    if(b-t>h/rows*.30 && count>w*h/(rows*columns)*.035)parts.push({l,r,t,b,count});
  }
  const out=[];
  for(let j=0;j<rows;j++){
    const members=parts.filter(a=>Math.min(rows-1,Math.floor((a.t+a.b)*.5/h*rows))===j).sort((a,b)=>b.count-a.count).slice(0,columns).sort((a,b)=>(a.l+a.r)-(b.l+b.r));
    if(members.length!==columns)throw Error(file+' row '+j+' has '+members.length+' figures');
    out.push(members.map(({l,r,t,b})=>({left:Math.max(0,l-1),top:Math.max(0,t-1),width:Math.min(w-1,r+1)-Math.max(0,l-1)+1,height:Math.min(h-1,b+1)-Math.max(0,t-1)+1})));
  }
  return out;
}
const generation={people:{},mon:{}};
const compact=image=>image.png({palette:true,colours:240,effort:4,dither:.45});
async function crop(file,col,row,nx,ny) {
  const {width,height}=await sharp(file).metadata(),cx=Math.round(col*width/nx),cy=Math.round(row*height/ny);
  const data=await sharp(file).extract({left:cx,top:cy,width:Math.round((col+1)*width/nx)-cx,height:Math.round((row+1)*height/ny)-cy}).ensureAlpha().png().toBuffer();
  return isolate(data);
}
async function isolate(data) {
  // Isolate the figure from stray ink belonging to its neighbour at a cell
  // boundary. Keep disconnected accessories that lie inside its silhouette box.
  const {data:raw,info}=await sharp(data).ensureAlpha().raw().toBuffer({resolveWithObject:true});
  const w=info.width,h=info.height,seen=new Uint8Array(w*h),q=new Int32Array(w*h);let biggest=null;
  for(let n=0;n<w*h;n++){
    if(seen[n]||raw[n*4+3]<40)continue;
    let count=1,i=0,l=w,r=0,t=h,b=0;q[0]=n;seen[n]=1;
    while(i<count){const j=q[i++],x=j%w,y=Math.floor(j/w);l=Math.min(l,x);r=Math.max(r,x);t=Math.min(t,y);b=Math.max(b,y);
      const add=k=>{if(!seen[k]&&raw[k*4+3]>=40){seen[k]=1;q[count++]=k;}};
      if(x)add(j-1);if(x<w-1)add(j+1);if(y)add(j-w);if(y<h-1)add(j+w);
    }
    if(!biggest||count>biggest.count)biggest={count,l,r,t,b};
  }
  if(!biggest||biggest.count<w*h*.008)throw Error('Empty artwork cell');
  const margin=Math.ceil(Math.max(w,h)*.025),l=Math.max(0,biggest.l-margin),t=Math.max(0,biggest.t-margin);
  const r=Math.min(w,biggest.r+1+margin),b=Math.min(h,biggest.b+1+margin);
  const clipped=await sharp(data).extract({left:l,top:t,width:r-l,height:b-t}).png().toBuffer();
  return sharp(clipped).trim({background:'#00000000',threshold:7}).png().toBuffer();
}
async function face(file,id) {
  const image=sharp(file).resize({width:820,height:820,fit:'inside',withoutEnlargement:true});
  return compact(image).toFile(join(out,'people',id+'-face.png'));
}
async function packPerson(id) {
  const original=Object.hasOwn(cast,id);
  const source=original?join(sheet,'cast',id+'.png'):join(work,'profiles',id+'.png');
  const cel=join(work,'cels',id+'.png'),steps=join(sheet,'walk',id+'.png');
  const drawn=turnarounds.has(id)?await drawnRow(id):null;
  if(original && !drawn)throw Error('Missing TV turnaround '+id);
  let poses;
  if(drawn) poses=drawn.slice(1).map(img=>[img]);
  else if(exists(steps)){
    const [front,other,left,back]=await Promise.all([[0,0],[1,0],[0,1],[1,1]].map(([c,r])=>crop(steps,c,r,2,2)));
    poses=[[front,other],[left],[back]];
  } else {
    const full=join(work,'cut-angles',id+'-front.png'),cut=join(work,'cut-profiles',id+'.png');
    const front=await isolate(exists(full)?full:(exists(cut)?cut:source));
    poses=[[front],[front],[front]];
  }
  if(!drawn)for(const [r,name] of ['front','left','back'].entries()){
    const alternate=join(work,'cut-angles',id+'-'+name+'.png');
    if(exists(alternate))poses[r]=[await isolate(alternate)];
  }
  let portrait;
  if(exists(cel)){
    let pixels=fs.readFileSync(cel);
    if(id==='ash'){
      // In EP004 the Samurai touches Ash's sleeve. Preserve the brim, tufts
      // and fingers from the cel with a hand-traced holdout at the overlap.
      const m=await sharp(pixels).metadata();
      const path='M305 0H461Q477 20 480 73L502 71V327H211L217 254Q227 243 266 221L279 211 299 193 311 190 308 185 282 192 303 181 291 179 276 184 297 168 280 172 294 162 277 166 282 157 253 162 273 151 267 146 280 139 252 142 275 128 252 129 271 114 243 126 245 115 266 92 247 109 247 91 233 92Q216 88 229 76Q247 62 291 56Q294 22 305 0Z';
      const mask=Buffer.from('<svg width="'+m.width+'" height="'+m.height+'" viewBox="0 0 578 327" preserveAspectRatio="none"><path fill="white" d="'+path+'"/></svg>');
      pixels=await sharp(pixels).ensureAlpha().composite([{input:mask,blend:'dest-in'}]).png().toBuffer();
    }
    portrait=await isolate(pixels);
  }
  else if(drawn)portrait=drawn[0];
  else {
    const body=poses[0][0];
    const {width,height}=await sharp(body).metadata();
    const cropped=await sharp(body).extract({left:0,top:0,width,height:Math.min(height,Math.round(height*.53))}).png().toBuffer();
    portrait=await sharp(cropped).trim({background:'#00000000'}).png().toBuffer();
  }
  await face(portrait,id);
  const authored={};
  for(const [name,rows] of [['action',[['walk',1],['run',1],['greet',1],['toss',1]]],['stride',[['walk',0],['walk',2],['run',0],['run',2]]]]){
    const file=join(sheet,'tv',name+'-'+id+'.png');
    if(!exists(file))continue;
    const boxes=await sheetRegions(file,4,6);
    const cells=await actorMotion.keyDrawings(file,boxes,id);
    rows.forEach(([clip,d],i)=>{authored[clip+'-'+d]=cells[i];});
  }
  if(authored['toss-1']){
    authored['command-1']=authored['toss-1'];
    authored['mend-1']=authored['greet-1'];
  }
  const dims=await actorMotion.pack(id,poses,join(out,'people'),authored,!!drawn);
  const idle=await celBounds(join(out,'people',id+'.png'),dims.w,dims.h,3);
  const count=actorMotion.FRAMES.idle;
  const stand=[0,1,2].map(d=>median(idle.slice(d*count,(d+1)*count).map(box=>box[3])));
  const rect=[0,1,2].map(d=>extent(idle.slice(d*count,(d+1)*count)));
  generation.people[id]={...dims,stand,rect,turns:!!(drawn||exists(steps)||exists(join(work,'cut-angles',id+'-back.png'))),cel:exists(cel)};
  console.log('Actor',id);

}
function median(values){
  const sorted=[...values].sort((a,b)=>a-b),n=sorted.length;
  return (sorted[(n-1)>>1]+sorted[n>>1])/2;
}
async function celBounds(file,w,h,rows) {
  const {data,info}=await sharp(file).ensureAlpha().extractChannel('alpha').raw().toBuffer({resolveWithObject:true});
  const count=info.width/w, result=[];
  if(!Number.isInteger(count) || info.height!==rows*h)throw Error('Bad cel grid '+file);
  for(let d=0;d<rows;d++)for(let f=0;f<count;f++){
    let left=w,top=h,right=-1,bottom=-1;
    for(let y=0;y<h;y++){
      const line=(d*h+y)*info.width+f*w;
      for(let x=0;x<w;x++){
        if(data[line+x]<40)continue;
        left=Math.min(left,x);right=Math.max(right,x);top=Math.min(top,y);bottom=y;
      }
    }
    if(right<left)throw Error('Empty cel '+file+' '+d+'/'+f);
    result.push([left,top,right-left+1,bottom-top+1]);
  }
  return result;
}
function extent(boxes){
  const x=Math.min(...boxes.map(b=>b[0])),y=Math.min(...boxes.map(b=>b[1]));
  return [x,y,Math.max(...boxes.map(b=>b[0]+b[2]))-x,Math.max(...boxes.map(b=>b[1]+b[3]))-y];
}
async function packSpecies() {
  for(const [id,species] of Object.entries(spec)){
    const dir=join(out,'mon'),record=JSON.parse(fs.readFileSync(join(dir,id+'.json')));
    const w=record.side,dm=species.height,frames={};
    for(const [clip,lenses] of Object.entries(record.lens)){
      const file=join(dir,id+(clip==='idle'?'':'-'+clip)+'.png');
      const boxes=await celBounds(file,w,w,4);
      if(boxes.length!==lenses.length)throw Error(id+' '+clip+' lens count');
      frames[clip]=boxes.map((box,i)=>[...box,lenses[i]/w]);
    }
    // Calibrate once on the unobstructed side view at rest. Preserve native
    // foreshortening in other views and the original size through every pose.
    const count=frames.idle.length/4;
    const neutral=median(frames.idle.slice(count,2*count).map(b=>b[3]*b[4]));
    const reference=record.length ? Math.max(record.length,...record.size) : neutral;
    const metresPerUnit=(dm/10)/reference;
    for(const poses of Object.values(frames))for(const pose of poses){
      pose[4]=Number((pose[4]*metresPerUnit).toPrecision(7));
    }
    const rect=[0,1,2,3].map(d=>extent(frames.idle.slice(d*count,(d+1)*count)));
    const reach=Math.max(...Object.values(frames).flat().map(b=>Math.max(b[2],b[3])*b[4]));
    generation.mon[id]={w,h:w,dex:species.dex,dm,rise:neutral*metresPerUnit,reach,rect,frames,detail:record.detail};
    // The same ink, textures and cel light as the field figure in every UI.
    const front=join(out,'mon',id+'-face.png');
    await Promise.all([
      compact(sharp(front).resize({width:194,height:194,fit:'inside'})).toFile(join(out,'icons',id+'.png')),
      sharp(front).png().toFile(join(out,'plates',id+'.png'))
    ]);
  }
}
(async()=>{
  for(const d of ['people','icons','plates'])fs.mkdirSync(join(out,d),{recursive:true});
  const requested=process.argv.slice(2);
  if(!requested.length||requested.includes('people')){
    for(const id of [...Object.keys(cast),...Object.keys(tv)])await packPerson(id);
  }else generation.people=JSON.parse(fs.readFileSync(join(out,'index.json'))).people;
  if(!requested.length||requested.includes('mon'))await packSpecies();
  else generation.mon=JSON.parse(fs.readFileSync(join(out,'index.json'))).mon;
  fs.writeFileSync(join(out,'index.json'),JSON.stringify(generation));
})().catch(e=>{console.error(e);process.exitCode=1;});
