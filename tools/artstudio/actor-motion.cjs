// Skin a drawn turnaround to hips, knees, shoulders and elbows. Sample each
// cel into its atlas offline; the Ruby game only selects a frame and an anchor.
const path=require('node:path');
const sharp=require(path.resolve(__dirname,'../../build/retina/npm/node_modules/sharp'));
const {lightCel}=require('./relief.cjs');
const {profile,stylize,sample}=require('./actor-stature.cjs');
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
function vertex(x,y,sideView,back,p,half,part){
  const leg=Math.abs(part)===1,arm=Math.abs(part)===2,side=Math.sign(part);
  const lean=(p.lean*.43+p.mend*.21+p.greet*.14+p.hit*-.23+(p.run?.16:0))*(sideView?-1:.36);
  let xx=x,yy=y;
  if(leg){
    const swing=side*p.step;
    const k=Math.max(0,-swing)*(p.run?.66:.37);
    if(y>.73)[xx,yy]=turn(xx,yy,x*.25,.73,sideView?k*smooth(.70,.84,y):0);
    [xx,yy]=turn(xx,yy,sideView?0:side*half*.35,.55,sideView?swing*(p.run?.84:.57):swing*.11);
    yy-=(sideView?.025:.095)*Math.max(0,swing)*smooth(.55,.91,y);
  } else {
    if(arm && y>.48){
      // The elbow leads the returning forearm; sleeves follow the shoulder.
      const bend=(p.run?.43:.19)*Math.max(0,p.swing*side)+p.greet*.29+p.mend*.44;
      [xx,yy]=turn(xx,yy,side*half*.74,.48,sideView?bend:-side*bend*.40);
    }
    if(arm){
      const leader=(sideView || side===(back?-1:1))?1:.08;
      const sig=sideView?1:-side;
      const throwAngle=p.toss*1.60*leader;
      const gesture=(p.greet*.98+p.mend*.68)*leader;
      const angle=-p.step*side*(sideView?.70:.23)+sig*(throwAngle+gesture+.32*p.lean);
      [xx,yy]=turn(xx,yy,side*half*.67,.32,angle);
    }
    // Torso, head and sleeves turn together around the hips.
    [xx,yy]=turn(xx,yy,0,.57,-lean);
    yy+=.037*p.mend+.024*p.greet+.045*p.lean+.004*p.breath;
  }
  if(p.w)yy-=(p.run?.035:.018)*Math.abs(p.step);
  return [xx,yy];
}
function cutLayers(base,box,dir){
  const [l,t,w,h]=box, cx=l+w/2, layers=new Map();
  for(const k of [-1,1,0,-2,2])layers.set(k,Buffer.alloc(W*H*4));
  const split=.58, side=dir===1;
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
  const seams=[[],[]];
  const start=t+Math.round(h*.29),end=t+Math.round(h*.68);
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
      if(detached){layers.get(sign*2).writeUInt32LE(val,k);if(v<.35)layers.get(0).writeUInt32LE(val,k);continue;}
      if(v>=split){
        if(duplicate){
          layers.get(1).writeUInt32LE(val,k);
          const far=layers.get(-1);
          for(let c=0;c<3;c++)far[k+c]=Math.round(base[k+c]*.78);far[k+3]=base[k+3];
        }else layers.get(sign).writeUInt32LE(val,k);
      }
      if(v<split+.065)layers.get(0).writeUInt32LE(val,k);
    }
  }
  return Array.from(layers);
}
const CEL=8;
function sampleFrame(layers,bounds,dir,p) {
  const out=Buffer.alloc(W*H*4);
  const [left,top,width,height]=bounds, cx=left+width/2, half=width/height*.5;
  for(const [part,buf] of layers){
    const grid=[],cols=Math.ceil((width+4)/CEL),rows=Math.ceil((height+4)/CEL);
    for(let j=0;j<=rows;j++){
      const line=[];grid.push(line);
      for(let i=0;i<=cols;i++){
        const x=left-2+i*(width+4)/cols,y=top-2+j*(height+4)/rows;
        const [u,v]=vertex((x-cx)/height,(y-top)/height,dir===1,dir===2,p,half,part);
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
async function prepare(source,proportions){
  const {data,info}=await sharp(source).ensureAlpha().trim({background:'#00000000',threshold:10})
    .resize({width:W-40,height:figure,fit:'inside'}).raw().toBuffer({resolveWithObject:true});
  const left=Math.floor((W-info.width)/2),top=H-14-info.height, base=Buffer.alloc(W*H*4);
  for(let y=0;y<info.height;y++)data.copy(base,(W*(top+y)+left)*4,y*info.width*4,(y+1)*info.width*4);
  const box=[left,top,info.width,info.height];
  const result=stylize(base,W,H,box,info.height,proportions);
  return [result,bounds(result)];
}
function bounds(src){
  let l=W,t=H,r=0,b=0;
  for(let y=0;y<H;y++)for(let x=0;x<W;x++)if(src[4*(y*W+x)+3]>12){
    l=Math.min(l,x);r=Math.max(r,x+1);t=Math.min(t,y);b=Math.max(b,y+1);
  }
  return [l,t,r-l,b-t];
}
async function keyDrawings(file,rows,id){
  const height=rows[0][0].height,width=Math.max(...rows.flat().map(b=>b.width));
  const scale=Math.min(figure/height,(W-12)/width);
  return Promise.all(rows.map(async boxes=>{
    const ground=Math.max(...boxes.map(b=>b.top+b.height));
    return Promise.all(boxes.map(async b=>{
      const w=Math.max(1,Math.round(b.width*scale)),h=Math.max(1,Math.round(b.height*scale));
      const {data}=await sharp(file).extract(b).resize(w,h).ensureAlpha().raw().toBuffer({resolveWithObject:true});
      // Register the belt, not the silhouette centre: a reaching hand
      // must not push the whole body backwards between successive drawings.
      const waist=[];const belt=Math.floor(h*.52);
      for(let y=belt;y<belt+Math.max(2,Math.round(h*.05));y++)for(let x=0;x<w;x++)if(data[4*(y*w+x)+3]>128)waist.push(x);
      waist.sort((a,b)=>a-b);
      const pivot=waist.length?waist[waist.length>>1]:w/2;
      const left=Math.max(1,Math.min(W-w-1,Math.round(W/2-pivot))),top=Math.max(0,H-14-h-Math.round((ground-b.top-b.height)*scale));
      const dest=Buffer.alloc(W*H*4);
      for(let y=0;y<h && y+top<H;y++)data.copy(dest,((top+y)*W+left)*4,y*w*4,(y+1)*w*4);
      return stylize(dest,W,H,[left,top,w,h],height*scale,profile(id,true));
    }));
  }));
}
async function pack(id,poses,out,authored={},drawn=false){
  const proportions=profile(id,drawn);
  const directions=await Promise.all(poses.map(arr=>prepare(arr[0],proportions)));
  const neutral=directions.map(p=>p[0]);
  directions.forEach((pair,d)=>{pair[0]=cutLayers(pair[0],pair[1],d);});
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
        const frame=sequence?sequence[i]:sampleFrame(src,box,dir,motion(kind,t));
        const painted=lightCel(frame,W,H,true);
        for(let y=0;y<H;y++)painted.copy(raw,(dir*H+y)*stride+i*W*4,y*W*4,(y+1)*W*4);
      }
    }
    await sharp(raw,{raw:{width:count*W,height:3*H,channels:4}}).png({palette:true,colours:144,dither:0,effort:1})
      .toFile(path.join(out,id+(kind==='idle'?'':'-'+kind)+'.png'));
  }
  return {w:W,h:H,anchor:H-14,figure,head:proportions[1]};
}
module.exports={pack,keyDrawings,FRAMES};
