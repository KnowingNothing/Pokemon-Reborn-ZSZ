// Skin a drawn turnaround to hips, knees, shoulders and elbows. Sample each
// cel into its atlas offline; the Ruby game only selects a frame and an anchor.
const path=require('node:path');
const sharp=require(path.resolve(__dirname,'../../build/retina/npm/node_modules/sharp'));
const {lightCel}=require('./relief.cjs');
const {sample}=require('./actor-stature.cjs');
const {interpolate}=require('./inbetweens.cjs');
const counts=require('../../expedition/motion_frames.json');
const W=256,H=288,figure=245;
const FRAMES=Object.fromEntries(['idle','walk','run','greet','toss','mend','dodge','hurt','command'].map(k=>[k,counts[k]]));
const smooth=(a,b,x)=>{const f=Math.max(0,Math.min(1,(x-a)/(b-a)));return f*f*(3-2*f);};
function wave(t,keys){
  const pos=t*(keys.length-1),i=Math.floor(pos),f=pos-i;
  const a=keys[i],b=keys[i+1]??a,prev=keys[i-1]??a,next=keys[i+2]??b;
  return a*(2*f*f*f-3*f*f+1)+b*(3*f*f-2*f*f*f)
    +(b-prev)*.5*f*(1-f)*(1-f)+(next-a)*.5*f*f*(f-1);
}
function motion(kind,t) {
  const a=t*2*Math.PI,w=kind==='walk'||kind==='run',run=kind==='run';
  return {w,run,cycle:a,step:w?Math.sin(a):0,swing:w?Math.cos(a):0,
    lean:kind==='dodge'?wave(t,[0,.65,1,.75,.24,0]):run?.54:0,
    greet:kind==='greet'?wave(t,[0,.42,.95,1,.84,.48,0]):0,
    toss:kind==='toss'||kind==='command'?wave(t,[0,-.55,-.92,1,.84,.34,0]):0,
    mend:kind==='mend'?wave(t,[0,.46,.83,1,.87,.44,0]):0,
    hit:kind==='hurt'?wave(t,[0,1,.57,-.16,0]):0,
    breath:Math.sin(a), id:kind};
}
function turn(x,y,px,py,a){const c=Math.cos(a),s=Math.sin(a),dx=x-px,dy=y-py;return [px+c*dx-s*dy,py+s*dx+c*dy];}
// Locate pivots in the short body below the chin so head, sleeves and knees
// stay on their own layers even on a hat with a particularly high crown.
function joints(head) {
  const below=fraction=>head+(1-head)*fraction;
  return {shoulder:below(.065),elbow:below(.32),hip:below(.44),knee:below(.72)};
}
function vertex(x,y,sideView,back,p,half,part,j){
  const leg=Math.abs(part)===1,arm=Math.abs(part)===2,side=Math.sign(part);
  const lean=(p.lean*.43+p.mend*.21+p.greet*.14+p.hit*-.23+(p.run?.16:0))*(sideView?-1:.36);
  let xx=x,yy=y;
  if(leg){
    const swing=side*p.step;
    const k=Math.max(0,-swing)*(p.run?.66:.37);
    if(y>j.knee)[xx,yy]=turn(xx,yy,x*.25,j.knee,sideView?-k*smooth(j.knee-.03,j.knee+.09,y):0);
    const release=smooth(j.hip-.035,j.hip+.13,y);
    [xx,yy]=turn(xx,yy,sideView?0:side*half*.35,j.hip,release*swing*(sideView?(p.run?.75:.50):.11));
    yy-=(sideView?.025:.095)*Math.max(0,swing)*smooth(j.hip,.94,y);
  } else {
    if(arm && y>j.elbow){
      // The elbow leads the returning forearm; sleeves follow the shoulder.
      const bend=(p.run?.43:.19)*Math.max(0,p.swing*side)+p.greet*.29+p.mend*.44;
      [xx,yy]=turn(xx,yy,side*half*.74,j.elbow,sideView?bend:-side*bend*.40);
    }
    if(arm){
      const leader=(sideView || side===(back?-1:1))?1:.08;
      const sig=sideView?1:-side;
      const throwAngle=p.toss*1.60*leader;
      const gesture=(p.greet*.98+p.mend*.68)*leader;
      const angle=-p.step*side*(sideView?.70:.23)+sig*(throwAngle+gesture+.32*p.lean);
      [xx,yy]=turn(xx,yy,side*half*.67,j.shoulder,angle);
    }
    // Torso, head and sleeves turn together around the hips.
    [xx,yy]=turn(xx,yy,0,j.hip,-lean);
    yy+=.037*p.mend+.024*p.greet+.045*p.lean+.004*p.breath;
  }
  if(p.w)yy-=(p.run?.035:.018)*Math.abs(p.step);
  return [xx,yy];
}
// Trace the overlap between two shoes in a strict profile. An idle cel can
// show only a strip of the far leg. Complete its hidden half from the near
// leg before rotating either knee, so a passing step still has two shoes.
function profileOverlap(base,box,split){
  const [l,t,w,h]=box,rows=[],start=Math.floor(t+h*split);
  const ink=(x,y)=>{const k=(y*W+x)*4;return .27*base[k]+.55*base[k+1]+.18*base[k+2];};
  let score=0,tested=0;
  for(let y=start;y<t+h;y++){
    let a=l,b=l+w-1;
    while(a<=b && base[(W*y+a)*4+3]<64)a++;
    while(b>=a && base[(W*y+b)*4+3]<64)b--;
    if(b-a<5)continue;
    const width=b-a,previous=rows[y-1];
    const target=a+width*.30,range=Math.max(1,Math.round(width*.065));
    let best=-Infinity,position=Math.round(target),contrast=0;
    for(let x=Math.ceil(a+width*.13);x<=b-width*.48;x++){
      const shade=ink(x,y),ridge=Math.min(ink(x-range,y),ink(x+range,y))-shade;
      const value=ridge-Math.abs(x-target)*.43-(previous?Math.abs(x-previous.cut)*.8:0);
      if(value>best){best=value;position=x;contrast=ridge;}
    }
    rows[y]={cut:position,left:a,width};
    if(y>t+h*.77 && y<t+h*.96){tested++;if(contrast>8)score++;}
  }
  if(!tested || score/tested<=.31)return null;
  return rows.map((row,y)=>{
    const neighbors=rows.slice(Math.max(start,y-3),y+4).filter(Boolean);
    const fractions=neighbors.map(r=>(r.cut-r.left)/r.width).sort((a,b)=>a-b);
    const offset=Math.round(row.width*fractions[fractions.length>>1]);
    return {cut:row.left+offset,offset};
  });
}
function cutLayers(base,box,dir,j){
  const [l,t,w,h]=box, cx=l+w/2, layers=new Map();
  for(const k of [-1,1,0,-2,2])layers.set(k,Buffer.alloc(W*H*4));
  const split=j.hip+.02, side=dir===1;
  let separatedRows=0;
  for(let y=Math.floor(t+.78*h);y<Math.floor(t+.96*h);y++){
    let spans=0,len=0;
    for(let x=l;x<=l+w;x++){
      if(base[(y*W+x)*4+3]>35)len++;
      else if(len){if(len>=3)spans++;len=0;}
    }
    if(spans>1)separatedRows++;
  }
  const duplicate=side && separatedRows<h*.065;
  const overlaps=duplicate ? profileOverlap(base,box,split) : null;
  const seams=[[],[]];
  const start=t+Math.round(h*(j.shoulder-.015)),end=t+Math.round(h*(j.hip+.085));
  for(const [j,sign] of [-1,1].entries()){
    let last=-1,hits=0;
    for(let y=start;y<=end;y++){
      let gap=0;
      for(let i=0;i<w*.49;i++){
        const x=Math.round(cx+i*sign);
        if(base[(y*W+x)*4+3]<36){gap++;continue;}
        if(gap>=2 && i>w*.20){seams[j][y]=x;last=y;hits++;break;}
        gap=0;
      }
    }
    if(hits<h*.045){seams[j]=[];continue;}
    for(let y=end;y>=start;y--){
      if(seams[j][y]!==undefined)last=y;
      else seams[j][y]=seams[j][last];
    }
  }
  for(let y=t;y<t+h;y++){
    const v=(y-t)/h,outer=[seams[0][y]??-1,seams[1][y]??-1];
    for(let x=l;x<l+w;x++){
      const k=(y*W+x)*4;
      if(!base[k+3])continue;
      const val=base.readUInt32LE(k), sign=x<cx?-1:1;
      const limb=sign<0?outer[0]:outer[1],detached=limb>=0 && (x-limb)*sign>=0;
      if(detached){layers.get(sign*2).writeUInt32LE(val,k);if(v<j.shoulder+.045)layers.get(0).writeUInt32LE(val,k);continue;}
      if(v>=split){
        if(duplicate){
          const overlap=overlaps && overlaps[y],far=layers.get(-1);
          if(!overlap || x>=overlap.cut){
            layers.get(1).writeUInt32LE(val,k);
            const dx=overlap ? x-overlap.offset : x;
            if(!overlap || dx>=overlap.cut){
              const dest=4*(y*W+dx);
              for(let c=0;c<3;c++)far[dest+c]=Math.round(base[k+c]*.85);
              far[dest+3]=base[k+3];
            }
          }else far.writeUInt32LE(val,k);
        }else layers.get(sign).writeUInt32LE(val,k);
      }
      if(v<split+.065)layers.get(0).writeUInt32LE(val,k);
    }
  }
  return Array.from(layers);
}
const CEL=8;
function sampleFrame(layers,bounds,dir,p,joints) {
  const out=Buffer.alloc(W*H*4);
  const [left,top,width,height]=bounds, cx=left+width/2, half=width/height*.5;
  for(const [part,buf] of layers){
    const grid=[],cols=Math.ceil((width+4)/CEL),rows=Math.ceil((height+4)/CEL);
    for(let j=0;j<=rows;j++){
      const line=[];grid.push(line);
      for(let i=0;i<=cols;i++){
        const x=left-2+i*(width+4)/cols,y=top-2+j*(height+4)/rows;
        const [u,v]=vertex((x-cx)/height,(y-top)/height,dir===1,dir===2,p,half,part,joints);
        line.push([x,y,cx+u*height,top+v*height]);
      }
    }
    function tri(a,b,c){
      const abx=b[2]-a[2],aby=b[3]-a[3],acx=c[2]-a[2],acy=c[3]-a[3],det=abx*acy-aby*acx;
      if(Math.abs(det)<.02)return;
      const l=Math.max(0,Math.floor(Math.min(a[2],b[2],c[2]))),r=Math.min(W-1,Math.ceil(Math.max(a[2],b[2],c[2])));
      const t=Math.max(0,Math.floor(Math.min(a[3],b[3],c[3]))),end=Math.min(H-1,Math.ceil(Math.max(a[3],b[3],c[3])));
      for(let y=t;y<=end;y++)for(let x=l;x<=r;x++){
        const dx=x+.5-a[2],dy=y+.5-a[3],u=(dx*acy-dy*acx)/det,v=(abx*dy-aby*dx)/det;
        if(u<-.0001||v<-.0001||u+v>1.0001)continue;
        const xx=a[0]+u*(b[0]-a[0])+v*(c[0]-a[0])-.5,yy=a[1]+u*(b[1]-a[1])+v*(c[1]-a[1])-.5;
        sample(buf,W,H,xx,yy,out,(y*W+x)*4);
      }
    }
    for(let j=0;j<rows;j++)for(let i=0;i<cols;i++){
      const a=grid[j][i],b=grid[j][i+1],c=grid[j+1][i],d=grid[j+1][i+1];tri(a,b,c);tri(b,d,c);
    }
  }
  return out;
}
async function prepare(source){
  const {data,info}=await sharp(source).ensureAlpha().trim({background:'#00000000',threshold:10})
    .resize({width:W-40,height:figure,fit:'inside'}).raw().toBuffer({resolveWithObject:true});
  const left=Math.floor((W-info.width)/2),top=H-14-info.height, base=Buffer.alloc(W*H*4);
  for(let y=0;y<info.height;y++)data.copy(base,(W*(top+y)+left)*4,y*info.width*4,(y+1)*info.width*4);
  return [base,[left,top,info.width,info.height]];
}
async function keyDrawings(file,rows){
  const walking=rows[0].map(b=>b.height).sort((a,b)=>a-b);
  const height=(walking[2]+walking[3])*.5;
  const width=Math.max(...rows.flat().map(b=>b.width));
  const maxRise=Math.max(...rows.map(row=>Math.max(...row.map(b=>b.top+b.height))-Math.min(...row.map(b=>b.top))));
  const scale=Math.min(figure/height,(W-12)/width,(H-16)/maxRise);
  return Promise.all(rows.map(async boxes=>{
    const ground=Math.max(...boxes.map(b=>b.top+b.height));
    return Promise.all(boxes.map(async b=>{
      const w=Math.max(1,Math.round(b.width*scale)),h=Math.max(1,Math.round(b.height*scale));
      const {data}=await sharp(file).extract(b).resize(w,h).ensureAlpha().raw().toBuffer({resolveWithObject:true});
      // Register the belt, not the silhouette centre: a reaching hand
      // must not push the whole body backwards between successive drawings.
      const waist=[];const belt=Math.floor(h*.64);
      for(let y=belt;y<belt+Math.max(2,Math.round(h*.05));y++)for(let x=0;x<w;x++)if(data[4*(y*w+x)+3]>128)waist.push(x);
      waist.sort((a,b)=>a-b);
      const pivot=waist.length?waist[waist.length>>1]:w/2;
      const left=Math.max(1,Math.min(W-w-1,Math.round(W/2-pivot))),top=Math.max(0,H-14-h-Math.round((ground-b.top-b.height)*scale));
      const dest=Buffer.alloc(W*H*4);
      for(let y=0;y<h && y+top<H;y++)data.copy(dest,((top+y)*W+left)*4,y*w*4,(y+1)*w*4);
      return dest;
    }));
  }));
}
async function pack(id,poses,out,authored={}){
  const head=require('./chibi_heads.json')[id];
  if(!(head>=.34 && head<=.55))throw Error('Missing crown-to-chin measurement for '+id);
  const skeleton=joints(head);
  const directions=await Promise.all(poses.map(prepare));
  const neutral=directions.map(p=>p[0]);
  directions.forEach((pair,d)=>{pair[0]=cutLayers(pair[0],pair[1],d,skeleton);});
  for(const [kind,count] of Object.entries(FRAMES)){
    const raw=Buffer.alloc(count*W*H*3*4),stride=count*W*4;
    for(let dir=0;dir<3;dir++){
      const cyclic=['idle','walk','run'].includes(kind);
      const keys=authored[kind+'-'+dir]?.slice();
      if(keys&&!cyclic){keys[0]=neutral[dir];keys[keys.length-1]=neutral[dir];}
      const sequence=keys?interpolate(keys,count,cyclic,W,H):null;
      const [src,box]=directions[dir];
      for(let i=0;i<count;i++){
        const t=i/(cyclic?count:count-1);
        const frame=sequence?sequence[i]:sampleFrame(src,box,dir,motion(kind,t),skeleton);
        const painted=lightCel(frame,W,H,true);
        for(let y=0;y<H;y++)painted.copy(raw,(dir*H+y)*stride+i*W*4,y*W*4,(y+1)*W*4);
      }
    }
    await sharp(raw,{raw:{width:count*W,height:3*H,channels:4}}).png({palette:true,colours:144,dither:0,effort:1})
      .toFile(path.join(out,id+(kind==='idle'?'':'-'+kind)+'.png'));
  }
  return {w:W,h:H,anchor:H-14,figure,head};
}
module.exports={pack,keyDrawings,FRAMES};
