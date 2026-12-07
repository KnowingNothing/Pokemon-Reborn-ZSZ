// Low-frequency ground colour sampled from the very paintings used by each map.
const fs=require('node:fs'), path=require('node:path');
const sharp=require(path.resolve(__dirname,'../../build/retina/npm/node_modules/sharp'));
const base=process.argv[2], field=path.join(base,'land'),cities=path.join(base,'city/atlas');
async function rgb(file,w,h){
  return sharp(file).removeAlpha().toColourspace('srgb').resize(w,h,{fit:'fill',kernel:'cubic'}).raw().toBuffer();
}
(async()=>{
  const chunks=fs.readdirSync(field).map(name=>/^(\d+)_(\d+)\.png$/.exec(name)).filter(Boolean);
  const w=16*(1+Math.max(...chunks.map(m=>Number(m[1])))),h=16*(1+Math.max(...chunks.map(m=>Number(m[2]))));
  const pixels=Buffer.alloc(w*h*3),out={};
  for(const [name,col,row] of chunks){
    const b=await rgb(path.join(field,name),16,16);
    for(let y=0;y<16;y++)b.copy(pixels,((row*16+y)*w+col*16)*3,y*48,y*48+48);
  }
  out.island=[w,h,pixels.toString('base64')];
  for(const name of fs.readdirSync(cities).filter(n=>/^\d+\.png$/.test(n))){
    const values=await rgb(path.join(cities,name),88,58);
    out[path.basename(name,'.png')]=[88,58,values.toString('base64')];
  }
  fs.writeFileSync(path.join(base,'ground-light.json'),JSON.stringify(out));
})().catch(err=>{console.error(err);process.exitCode=1;});
