// Skin a drawn turnaround to hips, knees, shoulders and elbows. Sample each
// cel into its atlas offline; the Ruby game only selects a frame and an anchor.
const path=require('node:path');
const sharp=require(path.resolve(__dirname,'../../build/retina/npm/node_modules/sharp'));
const {lightCel}=require('./relief.cjs');
const W=232,H=238,figure=201;
const FRAMES={idle:6,walk:8,run:8,greet:7,toss:7,mend:7,dodge:6,hurt:5,command:6};
const smooth=(a,b,x)=>{const f=Math.max(0,Math.min(1,(x-a)/(b-a)));return f*f*(3-2*f);};
function wave(t,keys){const x=t*(keys.length-1),i=Math.floor(x);return keys[i]+((keys[i+1]??keys[i])-keys[i])*(x-i);}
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
        const xx=Math.floor(a[0]+u*(b[0]-a[0])+v*(c[0]-a[0])),yy=Math.floor(a[1]+u*(b[1]-a[1])+v*(c[1]-a[1]));
        if(xx<0||yy<0||xx>=W||yy>=H)continue;
        const src=(yy*W+xx)*4, dst=(y*W+x)*4;
        if(buf[src+3])out.writeUInt32LE(buf.readUInt32LE(src),dst);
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
  const box=[left,top,info.width,info.height];
  return [base,box];
}
async function keyDrawings(file,rows){
  const all=rows.flat(),height=Math.max(...all.map(b=>b.height)),width=Math.max(...all.map(b=>b.width));
  const scale=Math.min(figure/height,(W-10)/width);
  return Promise.all(rows.map(async boxes=>{
    const ground=Math.max(...boxes.map(b=>b.top+b.height));
    return Promise.all(boxes.map(async b=>{
      const w=Math.max(1,Math.round(b.width*scale)),h=Math.max(1,Math.round(b.height*scale));
      const {data}=await sharp(file).extract(b).resize(w,h).ensureAlpha().raw().toBuffer({resolveWithObject:true});
      const left=Math.round((W-w)/2),top=Math.max(0,H-14-h-Math.round((ground-b.top-b.height)*scale));
      const dest=Buffer.alloc(W*H*4);
      for(let y=0;y<h && y+top<H;y++)data.copy(dest,((top+y)*W+left)*4,y*w*4,(y+1)*w*4);
      return dest;
    }));
  }));
}
async function pack(id,poses,out,authored={}){
  const directions=await Promise.all(poses.map(arr=>Promise.all(arr.map(prepare))));
  directions.forEach((variants,d)=>variants.forEach(pair=>{pair[0]=cutLayers(pair[0],pair[1],d);}));
  for(const [kind,count] of Object.entries(FRAMES)){
    const raw=Buffer.alloc(count*W*H*3*4),stride=count*W*4;
    for(let dir=0;dir<3;dir++)for(let i=0;i<count;i++){
      const cyclic=['idle','walk','run'].includes(kind), t=i/(cyclic?count:count-1);
      const variants=directions[dir],alt=(kind==='walk'||kind==='run')&&variants.length>1&&i>=count/2?1:0;
      const [src,box]=variants[alt],keys=authored[kind+'-'+dir];
      const frame=keys ? keys[cyclic?Math.floor(i*keys.length/count):Math.round(t*(keys.length-1))] : sampleFrame(src,box,dir,motion(kind,t));
      const painted=lightCel(frame,W,H,true);
      for(let y=0;y<H;y++)painted.copy(raw,(dir*H+y)*stride+i*W*4,y*W*4,(y+1)*W*4);
    }
    await sharp(raw,{raw:{width:count*W,height:3*H,channels:4}}).png({palette:true,colours:144,dither:0,effort:1})
      .toFile(path.join(out,id+(kind==='idle'?'':'-'+kind)+'.png'));
  }
  return {w:W,h:H,anchor:H-14,figure};
}
module.exports={pack,keyDrawings,FRAMES};
