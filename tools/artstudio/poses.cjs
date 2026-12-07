// Extract authentic alternate field poses from their approved crop windows.
const fs=require('node:fs'),path=require('node:path'),cp=require('node:child_process');
const root=path.resolve(__dirname,'../..'),base=path.join(root,'local/atelier');
const sharp=require(path.join(root,'build/retina/npm/node_modules/sharp')),spec=require('./angles.json');
(async()=>{
  const out=path.join(base,'cut-angles');fs.mkdirSync(out,{recursive:true});
  for(const [key,entry] of Object.entries(spec)){
    const image=path.join(base,'angles',key+'.jpg'),clip=path.join(out,key+'-crop.png'),dest=path.join(out,key+'.png');
    const {width,height}=await sharp(image).metadata(),[x,y,w,h]=entry.rect;
    const left=Math.round(x*width),top=Math.round(y*height),wide=Math.min(width-left,Math.round(w*width)),high=Math.min(height-top,Math.round(h*height));
    await sharp(image).extract({left,top,width:wide,height:high}).resize({height:Math.max(high,480)}).png().toFile(clip);
    if(entry.mask){
      const size=await sharp(clip).metadata();
      const mask=Buffer.from('<svg width="'+size.width+'" height="'+size.height+'" viewBox="0 0 140 250" preserveAspectRatio="none"><path d="'+entry.mask+'" fill="white"/></svg>');
      await sharp(clip).ensureAlpha().composite([{input:mask,blend:'dest-in'}]).png().toFile(dest);
    }else cp.execFileSync(path.join(root,'build/retina/cutout'),[clip,dest,...entry.point.map(String)]);
    if(entry.flip){
      const data=await sharp(dest).flop().png().toBuffer();fs.writeFileSync(dest,data);
    }
    fs.unlinkSync(clip);
  }
})().catch(e=>{console.error(e);process.exitCode=1;});
