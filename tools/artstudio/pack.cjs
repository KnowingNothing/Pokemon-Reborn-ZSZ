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
// Each registered model or action cell has its own transparent gutter. Keep
// disconnected details such as earrings and shoe laces inside that cell.
async function sheetRegions(file,rows,columns=4) {
  const {data,info}=await sharp(file).ensureAlpha().extractChannel('alpha').raw().toBuffer({resolveWithObject:true});
  const {width,height}=info;
  return Array.from({length:rows},(_,row)=>Array.from({length:columns},(_,col)=>{
    const x0=Math.round(width*col/columns),x1=Math.round(width*(col+1)/columns);
    const y0=Math.round(height*row/rows),y1=Math.round(height*(row+1)/rows);
    let left=x1,top=y1,right=-1,bottom=-1;
    for(let y=y0;y<y1;y++)for(let x=x0;x<x1;x++){
      if(data[y*width+x]<12)continue;
      left=Math.min(left,x);top=Math.min(top,y);right=Math.max(right,x);bottom=y;
    }
    if(right<left)throw Error('Empty figure: '+file+' '+row+'/'+col);
    return {left,top,width:right-left+1,height:bottom-top+1};
  }));
}
const generation={people:{},mon:{}};
const compact=image=>image.png({palette:true,colours:240,effort:4,dither:.45});
async function face(file,id) {
  const image=sharp(file).resize({width:820,height:820,fit:'inside',withoutEnlargement:true});
  return compact(image).toFile(join(out,'people',id+'-face.png'));
}
async function packPerson(id) {
  const [portrait,...poses]=await drawnRow(id);
  await face(portrait,id);
  const authored={};
  for(const [name,rows] of [['action',[['walk',1],['run',1],['greet',1],['toss',1]]],['stride',[['walk',0],['walk',2],['run',0],['run',2]]]]){
    const file=join(sheet,'tv',name+'-'+id+'.png');
    if(!exists(file))continue;
    const boxes=await sheetRegions(file,4,6);
    const cells=await actorMotion.keyDrawings(file,boxes);
    rows.forEach(([clip,d],i)=>{authored[clip+'-'+d]=cells[i];});
  }
  if(authored['toss-1']){
    authored['command-1']=authored['toss-1'];
    authored['mend-1']=authored['greet-1'];
  }
  const dims=await actorMotion.pack(id,poses,join(out,'people'),authored);
  const idle=await celBounds(join(out,'people',id+'.png'),dims.w,dims.h,3);
  const count=actorMotion.FRAMES.idle;
  const stand=[0,1,2].map(d=>median(idle.slice(d*count,(d+1)*count).map(box=>box[3])));
  const rect=[0,1,2].map(d=>extent(idle.slice(d*count,(d+1)*count)));
  generation.people[id]={...dims,stand,rect,turns:true};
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
