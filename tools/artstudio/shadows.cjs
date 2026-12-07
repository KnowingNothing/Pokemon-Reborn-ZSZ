// Bake the affine projection of each silhouette at two sun inclinations.
// Continuous bilinear sampling preserves narrow limbs without strip seams.
const fs=require('node:fs'),path=require('node:path'),crypto=require('node:crypto');
const root=path.resolve(__dirname,'../..'),sharp=require(path.join(root,'build/retina/npm/node_modules/sharp'));
const base=path.join(root,'local/atelier/library'),cache=path.join(root,'local/atelier/shadow-state.json');
const hash=b=>crypto.createHash('sha256').update(b).digest('hex'),version=hash(fs.readFileSync(__filename));
const old=fs.existsSync(cache)?JSON.parse(fs.readFileSync(cache)):{},files={},soles={people:{},mon:{}};
const index=JSON.parse(fs.readFileSync(path.join(base,'index.json'))),jobs=[];
for(const [group,entries] of Object.entries(soles)){
  fs.mkdirSync(path.join(base,'shadow',group),{recursive:true});
  for(const [id,meta] of Object.entries(index[group])){
    entries[id]={};
    const moves=group==='people'?['greet','toss','mend','dodge','hurt','command']:['greet','strike','beam','burst','hurt','dodge'];
    for(const clip of ['idle','walk','run',...moves])jobs.push({group,id,meta,clip});
  }
}
async function bake({group,id,meta,clip}){
  const key=group+'/'+id+(clip==='idle'?'':'-'+clip)+'.png',dest=path.join(base,'shadow',key);
  const source=fs.readFileSync(path.join(base,key)),sum=hash(source);
  if(old.version===version && old.files[key]?.sum===sum && fs.existsSync(dest)){
    files[key]=old.files[key];soles[group][id][clip]=files[key].anchors;return;
  }
  const w=meta.w/2,h=meta.h/2,rows=group==='people'?3:4;
  const info=await sharp(source).metadata(),n=info.width/meta.w;
  const stride=w*n;
  const src=await sharp(source).resize(stride,h*rows).ensureAlpha().extractChannel('alpha').raw().toBuffer();
  const cw=Math.ceil(w+h*.54)+4,ch=Math.ceil(h*.64)+4,ow=cw*n,oh=ch*rows*4;
  const out=Buffer.alloc(ow*oh*4),anchors=[];
  for(let d=0;d<rows;d++)for(let k=0;k<n;k++){
    const offset=d*h*stride+k*w;
    let foot=0;
    for(let v=h-1;v>=0&&!foot;v--){
      let count=0;for(let u=0;u<w;u++)if(src[offset+v*stride+u]>=84 && ++count>=2){foot=(v+1)*2;break;}
    }
    anchors.push(foot || Math.round(meta.h*.94));
    for(let variant=0;variant<4;variant++){
      const shear=[.27,-.27,.52,-.52][variant];
      for(let y=1;y<ch-1;y++){
        const depth=(y+.5-ch*.5)/.64, sy=h*.5-depth-.5, iy=Math.floor(sy);
        if(iy<0 || iy+1>=h)continue;
        const ty=sy-iy, sx0=w*.5-cw*.5-shear*depth,fade=.70+.30*sy/h;
        const first=Math.max(1,Math.ceil(-sx0)),last=Math.min(cw-1,Math.ceil(w-1-sx0));
        const a=offset+iy*stride, low=a+stride;
        let j=(((variant*rows+d)*ch+y)*ow+k*cw+first)*4;
        for(let x=first;x<last;x++,j+=4){
          const sx=sx0+x,ix=Math.floor(sx),t=sx-ix;
          const above=src[a+ix]*(1-t)+src[a+ix+1]*t,below=src[low+ix]*(1-t)+src[low+ix+1]*t;
          const opacity=(above+(below-above)*ty)*fade;
          if(opacity>1){out[j]=out[j+1]=out[j+2]=255;out[j+3]=Math.round(opacity);}
        }
      }
    }
  }
  await sharp(out,{raw:{width:ow,height:oh,channels:4}}).png({palette:true,colours:40,dither:0,effort:1}).toFile(dest);
  files[key]={sum,anchors};soles[group][id][clip]=anchors;
}
(async()=>{
  let i=0;
  async function worker(){while(i<jobs.length)await bake(jobs[i++]);}
  await Promise.all(Array.from({length:3},worker));
  fs.writeFileSync(path.join(base,'soles.json'),JSON.stringify(soles));
  fs.writeFileSync(cache+'.tmp',JSON.stringify({version,files}));fs.renameSync(cache+'.tmp',cache);
  console.log('Projected silhouettes and foot anchors: '+jobs.length+' sheets.');
})().catch(e=>{console.error(e);process.exitCode=1;});
