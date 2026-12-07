// Package source artwork without changing its palette, face or proportions.
const fs=require('node:fs'), path=require('node:path');
const root=path.resolve(__dirname,'../..'), work=path.join(root,'local/atelier'), sheet=path.join(root,'expedition/illustrations');
const sharp=require(path.join(root,'build/retina/npm/node_modules/sharp'));
const out=path.join(work,'library');
const spec=require('./species.json'), cast=require('./cast.json').characters, tv=require('./animation.json');
const exists=fs.existsSync,join=path.join;
const tileW=248,tileH=304;
const generation={people:{},mon:{}};
const compact=image=>image.png({palette:true,colours:240,effort:4,dither:.45});
const clear={r:0,g:0,b:0,alpha:0};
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
async function illustratedWalk(id,poses,group='people') {
  const layers=[];
  for(let r=0;r<poses.length;r++){
    const frames=poses[r];
    for(let c=0;c<4;c++){
      // Ground anchors coincide for both key poses. Short passing poses have
      // a slight knee bend, while the contact poses retain full height.
      const source=frames[c%frames.length];
      const riser=(c%2===0?0:2);
      const {data,info}=await sharp(source).resize({width:tileW-8,height:tileH-8-riser,fit:'inside'}).png().toBuffer({resolveWithObject:true});
      layers.push({input:data,left:c*tileW+Math.floor((tileW-info.width)/2),top:r*tileH+tileH-info.height-4-riser});
    }
  }
  const pic=sharp({create:{width:tileW*4,height:tileH*poses.length,channels:4,background:clear}}).composite(layers);
  await compact(pic).toFile(join(out,group,id+'.png'));
}
async function packPerson(id) {
  const original=Object.hasOwn(cast,id);
  const source=original?join(sheet,'cast',id+'.png'):join(work,'profiles',id+'.png');
  const cel=join(work,'cels',id+'.png'),steps=join(sheet,'walk',id+'.png');
  const parts=original?await Promise.all([[0,0],[1,0],[0,1],[1,1]].map(([c,r])=>crop(source,c,r,2,2))):null;
  let poses;
  const strides=join(sheet,'strides',id+'.png');
  if(exists(strides)){
    poses=await Promise.all([0,1,2].map(c=>Promise.all([0,1].map(r=>crop(strides,c,r,3,2)))));
  } else if(exists(steps)){
    const [front,other,left,back]=await Promise.all([[0,0],[1,0],[0,1],[1,1]].map(([c,r])=>crop(steps,c,r,2,2)));
    poses=[[front,other],[left],[back]];
  } else if(parts) poses=[[parts[1]],[parts[2]],[parts[3]]];
  else {
    const full=join(work,'cut-angles',id+'-front.png');
    const cut=join(work,'cut-profiles',id+'.png');
    const solid=exists(full)?full:(exists(cut)?cut:source);
    const front=await isolate(solid);poses=[[front],[front],[front]];
  }
  for(const [r,name] of ['front','left','back'].entries()){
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
  else if(parts)portrait=parts[0];
  else {
    const body=poses[0][0];
    const {width,height}=await sharp(body).metadata();
    const cropped=await sharp(body).extract({left:0,top:0,width,height:Math.min(height,Math.round(height*.53))}).png().toBuffer();
    portrait=await sharp(cropped).trim({background:'#00000000'}).png().toBuffer();
  }
  await Promise.all([face(portrait,id),illustratedWalk(id,poses)]);
  generation.people[id]={w:tileW,h:tileH,turns:!!(parts||exists(steps)||exists(join(work,'cut-angles',id+'-back.png'))),cel:exists(cel)};
}
async function usedRect(image,side,d) {
  const {data,info}=await sharp(image).extract({left:0,top:d*side,width:4*side,height:side}).ensureAlpha().raw().toBuffer({resolveWithObject:true});
  let l=side,t=side,r=0,b=0;for(let y=0;y<side;y++)for(let x=0;x<info.width;x++){
    if(data[(y*info.width+x)*4+3]<24)continue;
    const u=x%side;l=Math.min(l,u);t=Math.min(t,y);r=Math.max(r,u);b=Math.max(b,y);
  }
  if(r<=l||b<=t)throw Error('Empty Pokémon walk frame');
  return [l,t,r-l+1,b-t+1];
}
async function packSpecies() {
  for(const [id,species] of Object.entries(spec)){
    const model=join(out,'mon',id+'.png'),record=JSON.parse(fs.readFileSync(join(out,'mon',id+'.json')));
    const w=record.side;
    const rect=await Promise.all([0,1,2,3].map(d=>usedRect(model,w,d)));
    generation.mon[id]={w,h:w,dex:species.dex,dm:species.height,rect};
    const key=join(work,'keys',(id==='zarude'?10192:species.dex)+'.png');
    const unique=id==='tangrowth_pulse';
    const ref=unique?join(out,'mon',id+'-face.png'):key;
    const front=await sharp(ref).trim({background:'#00000000',threshold:8}).png().toBuffer();
    await Promise.all([
      compact(sharp(front).resize({width:194,height:194,fit:'inside'})).toFile(join(out,'icons',id+'.png')),
      compact(sharp(front)).toFile(join(out,'plates',id+'.png'))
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
