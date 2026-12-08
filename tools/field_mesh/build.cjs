// Bake camera-independent posed vertices. The Mac renderer supplies the lens,
// depth test, light and viewing direction on each actual simulation frame.
const fs=require('node:fs'), path=require('node:path'),http=require('node:http');
const crypto=require('node:crypto'),zlib=require('node:zlib');
const root=path.resolve(__dirname,'../..'),studio=path.join(root,'tools/artstudio'),work=path.join(root,'local/atelier');
const deps=path.join(root,'build/retina/npm/node_modules'),target=path.join(work,'field-models');
const {chromium}=require(path.join(deps,'playwright-core'));
const spec=require(path.join(studio,'species.json')),counts=require(path.join(root,'expedition/mesh_clips.json'));
const forms=require('./forms.json'),anatomy=require('./anatomy.json');
const partsFor=id=>{
  const base=id.split('_')[0];
  const tissue=Object.keys(anatomy.parts).find(part=>anatomy.parts[part].split(' ').includes(id)||anatomy.parts[part].split(' ').includes(base));
  if(!tissue)throw Error('Anatomy missing for '+id);
  return {tissue,grounded:!anatomy.suspended.split(' ').includes(base),surfaces:anatomy.surfaces[id]||anatomy.surfaces[base]||{}};
};
const entry=fs.readFileSync(path.join(studio,'render.js'),'utf8')+'\n'+fs.readFileSync(path.join(__dirname,'anatomy.js'),'utf8')+'\n'+fs.readFileSync(path.join(__dirname,'export.js'),'utf8');
const motion=fs.readFileSync(path.join(studio,'creature-motion.js'));
const hash=crypto.createHash('sha256').update(entry).update(motion).update(fs.readFileSync(__filename))
  .update(JSON.stringify(anatomy)).update(JSON.stringify(forms)).update(JSON.stringify(counts)).update(JSON.stringify(spec)).update(fs.readFileSync(path.join(work,'library/version')))
  .update(fs.readFileSync(path.join(studio,'checksums.json'))).digest('hex');
const selected=process.argv.slice(2),catalog=require(path.join(work,'library/index.json'));
const list=(selected.length?selected:Object.keys({...spec,...forms})).filter(id=>{
  const file=path.join(target,id+'.json');
  return !fs.existsSync(file)||!['.png','.mesh'].every(ext=>fs.existsSync(path.join(target,id+ext)))||JSON.parse(fs.readFileSync(file)).version!==hash;
});
async function main(){
  if(!list.length)return;
  fs.mkdirSync(target,{recursive:true});
  const server=http.createServer((req,res)=>{
    if(req.url==='/'){res.setHeader('Content-Type','text/html');return res.end('<script type="importmap">{"imports":{"three":"/three/build/three.module.js","three/addons/":"/three/examples/jsm/"}}</script><script type="module" src="/entry.js"></script>');}
    if(req.url==='/entry.js'||req.url==='/creature-motion.js'){res.setHeader('Content-Type','text/javascript');return res.end(req.url==='/entry.js'?entry:motion);}
    let file;if(/^\/mesh\/[a-z_]+\.glb$/.test(req.url))file=path.join(work,'forms',path.basename(req.url));
    else if(/^\/mesh\/\d+\.glb$/.test(req.url))file=path.join(work,'meshes',path.basename(req.url));
    else if(req.url.startsWith('/three/')&&!req.url.includes('..'))file=path.join(deps,req.url.slice(1));
    if(!file||!fs.existsSync(file)){res.writeHead(404);return res.end();}
    res.setHeader('Content-Type',file.endsWith('.js')?'text/javascript':file.endsWith('.wasm')?'application/wasm':'application/octet-stream');
    fs.createReadStream(file).pipe(res);
  });
  await new Promise(ok=>server.listen(0,'127.0.0.1',ok));
  let browser;
  try{
    browser=await chromium.launch({executablePath:process.env.CHROME_PATH||'/Applications/Google Chrome.app/Contents/MacOS/Google Chrome',args:['--use-angle=metal']});
    const page=await browser.newPage();let parts;
    await page.exposeFunction('writePoses',(clip,b64)=>{parts[clip]=Buffer.from(b64,'base64');});
    await page.exposeFunction('referenceHeight',id=>{
      const forms=require('./forms.json'),anatomy=require('./anatomy.json');
const partsFor=id=>{
  const base=id.split('_')[0];
  const tissue=Object.keys(anatomy.parts).find(part=>anatomy.parts[part].split(' ').includes(id)||anatomy.parts[part].split(' ').includes(base));
  if(!tissue)throw Error('Anatomy missing for '+id);
  return {tissue,grounded:!anatomy.suspended.split(' ').includes(base),surfaces:anatomy.surfaces[id]||anatomy.surfaces[base]||{}};
};
if(!catalog.mon[id])return null;
      const entry=catalog.mon[id],meta=JSON.parse(fs.readFileSync(path.join(work,'library/mon',id+'.json')));
      const f=meta.lens.idle.length/4;
      const extents=entry.frames.idle.slice(f,2*f).map((p,i)=>p[3]*meta.lens.idle[f+i]/entry.w).sort((a,b)=>a-b);
      return (extents[(f-1)>>1]+extents[f>>1])*.5;
    });
    await page.goto('http://127.0.0.1:'+server.address().port);await page.waitForFunction(()=>window.atelierReady);
    for(const id of list){
      parts={};
      const m=await page.evaluate(async({id,dex,counts,anatomy})=>window.exportFieldMesh(id,dex,counts,anatomy),{id,dex:spec[id]?.dex||id,counts,anatomy:partsFor(id)});
      const nr=Object.values(counts).reduce((a,b)=>a+b),header=Buffer.from(new Uint32Array([0x314d5246,m.vertices,m.indices,nr,m.materials]).buffer);
      if(m.indices%3 || Object.keys(parts).length!==Object.keys(counts).length)throw Error('Incomplete subject '+id);
      const body=Buffer.concat([header,...[m.fixed,m.faces,m.table].map(v=>Buffer.from(v,'base64')),...Object.keys(counts).map(c=>parts[c])]);
      const zip=zlib.deflateSync(body,{level:3});
      const size=Buffer.alloc(4);size.writeUInt32LE(body.length);
      const save=(ext,data)=>{const dest=path.join(target,id+ext);fs.writeFileSync(dest+'.tmp',data);fs.renameSync(dest+'.tmp',dest);};
      save('.mesh',Buffer.concat([size,zip]));save('.png',Buffer.from(m.texture,'base64'));
      save('.json',JSON.stringify({version:hash,vertices:m.vertices,triangles:m.indices/3,actions:m.actions,anatomy:m.anatomy,extents:m.extents}));
      console.log(id,m.vertices,'vertices');
    }
  } finally{if(browser)await browser.close();server.close();}
}
main().catch(e=>{console.error(e);process.exitCode=1;});
