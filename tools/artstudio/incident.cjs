// Two half-resolution masks per animation capture the left and right slopes of
// the ink drawing. The game chooses the lit slope for the current district.
const fs=require('node:fs'),path=require('node:path'),crypto=require('node:crypto');
const root=path.resolve(__dirname,'../..'),sharp=require(path.join(root,'build/retina/npm/node_modules/sharp'));
const gallery=path.join(root,'local/atelier/library'), state=path.join(root,'local/atelier/light-state.json');
const hash=bytes=>crypto.createHash('sha256').update(bytes).digest('hex');
const version=hash(fs.readFileSync(__filename));
const previous=fs.existsSync(state)?JSON.parse(fs.readFileSync(state)):{},done={};
const jobs=[];
for(const group of ['people','mon']){
  const dir=path.join(gallery,group);fs.mkdirSync(path.join(gallery,'light',group),{recursive:true});
  for(const name of fs.readdirSync(dir).filter(n=>n.endsWith('.png')&&!n.endsWith('-face.png'))){
    jobs.push([group,name]);
  }
}
async function build(group,name){
  const key=group+'/'+name, dst=path.join(gallery,'light',key);
  const source=fs.readFileSync(path.join(gallery,key)); done[key]=hash(source);
  if(previous.version===version && previous.files[key]===done[key] && fs.existsSync(dst))return;
  const meta=await sharp(source).metadata(),w=meta.width/2,h=meta.height/2;
  const {data}=await sharp(source).resize(w,h,{kernel:'cubic'}).ensureAlpha().raw().toBuffer({resolveWithObject:true});
  const depth=new Float32Array(w*h),luma=new Float32Array(w*h);
  for(let y=1;y<h-1;y++)for(let x=1;x<w-1;x++){
    const i=y*w+x,j=i*4;
    if(data[j+3]<45)continue;
    depth[i]=Math.min(depth[i-1]+1,depth[i-w]+1,depth[i-w-1]+1.414,depth[i-w+1]+1.414,20);
    luma[i]=(data[j]*.24+data[j+1]*.62+data[j+2]*.14)/255;
  }
  for(let y=h-2;y>0;y--)for(let x=w-2;x>0;x--){
    const i=y*w+x;
    if(depth[i])depth[i]=Math.min(depth[i],depth[i+1]+1,depth[i+w]+1,depth[i+w+1]+1.414,depth[i+w-1]+1.414);
  }
  const out=Buffer.alloc(w*2*h*4);
  for(let y=2;y<h-2;y++)for(let x=2;x<w-2;x++){
    const i=y*w+x,d=depth[i];if(d<1.1 || luma[i]<.075)continue;
    const weight=Math.exp(-d/7.4),ink=Math.min(1,(luma[i]-.075)*4);
    const nx=(depth[i+2]-depth[i-2])*.25*weight+(luma[i+2]-luma[i-2])*.40;
    const ny=(depth[i+w*2]-depth[i-w*2])*.25*weight;
    for(let side=0;side<2;side++){
      const incidence=nx*(side===0?1:-1)+ny*.35;
      if(incidence<=0)continue;
      const j=(y*2*w+side*w+x)*4;
      out[j]=out[j+1]=out[j+2]=255;
      out[j+3]=Math.min(255,Math.round(data[i*4+3]*ink*incidence));
    }
  }
  await sharp(out,{raw:{width:2*w,height:h,channels:4}}).png({palette:true,colours:48,dither:0,effort:1}).toFile(dst);
}
(async()=>{
  let i=0;
  async function worker(){while(i<jobs.length){const current=jobs[i++];await build(...current);}}
  await Promise.all(Array.from({length:3},worker));
  fs.writeFileSync(state+'.tmp',JSON.stringify({version,files:done}));fs.renameSync(state+'.tmp',state);
  console.log('Directional light masks: '+jobs.length+' motion sheets.');
})().catch(e=>{console.error(e);process.exitCode=1;});
