// Warp both keys towards the intermediate pose before combining their ink.
// A disappearing hand or overlapping leg takes its colour from one surface.
const fs=require('node:fs'),path=require('node:path'),os=require('node:os');
const {execFileSync}=require('node:child_process'),{sample}=require('./actor-stature.cjs');
function flows(keys,w,h){
  const dir=fs.mkdtempSync(path.join(os.tmpdir(),'expedition-cels-'));
  try{
    const input=path.join(dir,'keys'),file=path.join(dir,'flow');
    fs.writeFileSync(input,Buffer.concat(keys));
    execFileSync(path.resolve(__dirname,'../../build/retina/flow'),[String(w),String(h),String(keys.length),input,file]);
    const bytes=fs.readFileSync(file);
    return {vectors:new Int16Array(bytes.buffer,bytes.byteOffset,bytes.byteLength/2),joints:JSON.parse(fs.readFileSync(file+'.json'))};
  }finally{fs.rmSync(dir,{recursive:true,force:true});}
}
// A short distance guard skips empty canvas while keeping antialiased edges.
function distances(cel,w,h){
  const n=w*h,dist=new Float32Array(n);
  for(let i=0;i<n;i++){
    const inside=cel[i*4+3]>=100,x=i%w;
    const edge=inside && (x===0||x===w-1||cel[(i-1)*4+3]<100||cel[(i+1)*4+3]<100||
      i<w||i+w>=n||cel[(i-w)*4+3]<100||cel[(i+w)*4+3]<100);
    dist[i]=edge?.4:10000;
  }
  function visit(i,j,cost){
    const v=dist[j]+cost;
    if(v<dist[i])dist[i]=v;
  }
  for(let y=1;y<h;y++)for(let x=1;x<w-1;x++){
    const i=y*w+x;visit(i,i-1,1);visit(i,i-w,1);visit(i,i-w-1,1.414);visit(i,i-w+1,1.414);
  }
  for(let y=h-2;y>=0;y--)for(let x=w-2;x>=1;x--){
    const i=y*w+x;visit(i,i+1,1);visit(i,i+w,1);visit(i,i+w-1,1.414);visit(i,i+w+1,1.414);
  }
  for(let i=0;i<n;i++)if(cel[i*4+3]>=100)dist[i]=-dist[i];
  return dist;
}
// Moving least-squares rigid warp at control points from the head, neck,
// pelvis, knees, ankles and arms. Interpolate the warp on a small grid.
const CELL=5;
function mesh(jointsA,jointsB,w,h,t){
  const points=[];
  for(const [name,a] of Object.entries(jointsA)){
    const b=jointsB[name];if(!b||Math.min(a[2],b[2])<.12)continue;
    const c=Math.min(a[2],b[2]);
    points.push([a[0]*(1-t)+b[0]*t,a[1]*(1-t)+b[1]*t,a[0],a[1],b[0],b[1],Math.sqrt(c)]);
  }
  if(points.length<4)return null;
  const cols=Math.ceil(w/CELL)+1,rows=Math.ceil(h/CELL)+1,grid=new Float32Array(4*cols*rows),weights=new Float64Array(points.length);
  for(let y=0;y<rows;y++)for(let x=0;x<cols;x++){
    const u=x*CELL,v=y*CELL,j=4*(y*cols+x);
    let total=0,px=0,py=0,ax=0,ay=0,bx=0,by=0;
    for(let i=0;i<points.length;i++){
      const p=points[i],dx=u-p[0],dy=v-p[1],r=dx*dx+dy*dy+10,wt=p[6]/(r*r);
      total+=wt;px+=p[0]*wt;py+=p[1]*wt;ax+=p[2]*wt;ay+=p[3]*wt;bx+=p[4]*wt;by+=p[5]*wt;weights[i]=wt;
    }
    px/=total;py/=total;ax/=total;ay/=total;bx/=total;by/=total;
    let ar=0,ai=0,br=0,bi=0;
    for(let i=0;i<points.length;i++){
      const p=points[i],dx=p[0]-px,dy=p[1]-py,wt=weights[i];
      ar+=wt*(dx*(p[2]-ax)+dy*(p[3]-ay));ai+=wt*(dx*(p[3]-ay)-dy*(p[2]-ax));
      br+=wt*(dx*(p[4]-bx)+dy*(p[5]-by));bi+=wt*(dx*(p[5]-by)-dy*(p[4]-bx));
    }
    const dx=u-px,dy=v-py;
    const normA=Math.max(Math.hypot(ar,ai),1e-12),normB=Math.max(Math.hypot(br,bi),1e-12);
    grid[j]=ax+(ar*dx-ai*dy)/normA;grid[j+1]=ay+(ai*dx+ar*dy)/normA;
    grid[j+2]=bx+(br*dx-bi*dy)/normB;grid[j+3]=by+(bi*dx+br*dy)/normB;
  }
  return {grid,cols};
}
const clamp=(x,l,r)=>Math.max(l,Math.min(r,x));
function texel(x,y,w,h){return clamp(Math.round(y),0,h-1)*w+clamp(Math.round(x),0,w-1);}
function tween(a,b,regions,flow,pair,w,h,t){
  const out=Buffer.alloc(a.length),start=4*pair*w*h,back=start+2*w*h;
  const next=(pair+1)%flow.joints.length;
  const ma=regions[pair],mb=regions[next],net=mesh(flow.joints[pair],flow.joints[next],w,h,t);
  const vectors=flow.vectors, ca=Buffer.alloc(4),cb=Buffer.alloc(4),p=new Float64Array(4);
  for(let y=1;y<h-1;y++)for(let x=1;x<w-1;x++){
    if(net){
      const gx=Math.floor(x/CELL),gy=Math.floor(y/CELL),u=x/CELL-gx,v=y/CELL-gy;
      const j=4*(gy*net.cols+gx),row=4*net.cols,g=net.grid;
      for(let c=0;c<4;c++)p[c]=(g[j+c]*(1-u)+g[j+4+c]*u)*(1-v)+(g[j+row+c]*(1-u)+g[j+row+4+c]*u)*v;
    }else {p[0]=p[2]=x;p[1]=p[3]=y;}
    const ia=2*texel(p[0],p[1],w,h)+start,ib=2*texel(p[2],p[3],w,h)+back;
    // Use the photographic flow for small residuals. Anatomical anchors
    // stay in charge when a foot crosses the other leg between drawings.
    for(let c=0;c<2;c++){
      const delta=p[c+2]-p[c],limit=net?2.5:60;
      p[c]-=t*clamp(vectors[ia+c]/32-delta,-limit,limit);
      p[c+2]-=(1-t)*clamp(vectors[ib+c]/32+delta,-limit,limit);
    }
    const aidx=texel(p[0],p[1],w,h),bidx=texel(p[2],p[3],w,h);
    const sa=ma[aidx],sb=mb[bidx],j=4*(y*w+x);
    // Retain one ink contour on a crossing limb. Blending the opacity of
    // unmatched surfaces gives transparent shoes and detached coat hems.
    const nearA=t<0.5;
    if((nearA?sa:sb)>1.5)continue;
    const aa=sample(a,w,h,p[0],p[1],ca,0),ab=sample(b,w,h,p[2],p[3],cb,0);
    const coverage=nearA?aa:ab;
    if(!coverage)continue;
    const delta=Math.max(Math.abs(ca[0]-cb[0]),Math.abs(ca[1]-cb[1]),Math.abs(ca[2]-cb[2]));
    const shade=aa>230 && ab>230 && delta<32?t:(nearA?0:1);
    for(let c=0;c<3;c++)out[j+c]=Math.round(ca[c]*(1-shade)+cb[c]*shade);
    out[j+3]=coverage;
  }
  return out;
}
function interpolate(keys,count,loop,w,h){
  const flow=flows(keys,w,h),regions=keys.map(c=>distances(c,w,h));
  return Array.from({length:count},(_,i)=>{
    const progress=loop?i*keys.length/count:i*(keys.length-1)/(count-1),n=Math.floor(progress),f=progress-n;
    return f<.0001?keys[n]:tween(keys[n],keys[(n+1)%keys.length],regions,flow,n,w,h,f);
  });
}
module.exports={interpolate};
