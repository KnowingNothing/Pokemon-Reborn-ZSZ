// Cut the painted foreground at its native resolution. Rendering and collision
// use the same 720 x 480 artwork coordinate system, including indoor scenes.
const fs=require('node:fs'), path=require('node:path');
const root=path.resolve(__dirname,'../..'),src=path.join(root,'expedition/city');
const sharp=require(path.join(root,'build/retina/npm/node_modules/sharp'));
async function main(){
  const out=process.argv[2],rooms={};fs.mkdirSync(out,{recursive:true});
  const houses=fs.readFileSync(path.join(src,'addresses.txt'),'utf8').split(/\r?\n/)
    .filter(l=>/^\d/.test(l)).map(l=>l.split('|')[0].split(' ').slice(0,5).map(Number));
  for(const line of fs.readFileSync(path.join(src,'architecture.txt'),'utf8').split(/\r?\n/)){
    if(!line.trim()||line.startsWith('#'))continue;
    const [zone,baseline,...coords]=line.trim().split(/\s+/);
    const image=path.join(src,'atlas',zone+'.png'),{width,height}=await sharp(image).metadata();
    const kx=width/720,ky=height/480,points=coords.map(p=>p.split(',').map(Number));
    const xx=points.map(p=>p[0]*kx),yy=points.map(p=>p[1]*ky);
    const l=Math.floor(Math.min(...xx)),t=Math.floor(Math.min(...yy));
    const w=Math.min(width,Math.ceil(Math.max(...xx))+1)-l,h=Math.min(height,Math.ceil(Math.max(...yy))+1)-t;
    const poly=xx.map((x,i)=>(x-l).toFixed(2)+','+(yy[i]-t).toFixed(2)).join(' ');
    const leaves=houses.filter(([z,x,y])=>z===Number(zone)&&Math.abs(y-Number(baseline))<17&&x*kx>l&&x*kx<l+w)
      .map(([,x,y,width,height])=>'<rect x="'+((x-width*.49)*kx-l)+'" y="'+((y-height*.9)*ky-t)+'" width="'+width*.98*kx+'" height="'+height*.91*ky+'" fill="black"/>').join('');
    const mask=Buffer.from('<svg width="'+w+'" height="'+h+'"><defs><mask id="face"><polygon points="'+poly+'" fill="white"/>'+leaves+'</mask></defs><rect width="100%" height="100%" fill="white" mask="url(#face)"/></svg>');
    const layers=rooms[zone]||=[];const id=zone+'-'+layers.length;
    await sharp(image).extract({left:l,top:t,width:w,height:h}).ensureAlpha().composite([{input:mask,blend:'dest-in'}]).png().toFile(path.join(out,id+'.png'));
    layers.push([id,Number(baseline),l/kx,t/ky,w/kx,h/ky]);
  }
  fs.writeFileSync(path.join(out,'index.json'),JSON.stringify(rooms));
}
main().catch(e=>{console.error(e);process.exitCode=1;});
