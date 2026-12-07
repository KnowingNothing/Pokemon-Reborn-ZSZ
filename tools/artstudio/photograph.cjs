const fs=require('node:fs'),path=require('node:path'),http=require('node:http'),crypto=require('node:crypto');
const root=path.resolve(__dirname,'../..'), atelier=path.join(root,'local/atelier');
const deps=path.join(root,'build/retina/npm/node_modules');
const sharp=require(path.join(deps,'sharp'));
const {chromium}=require(path.join(deps,'playwright-core'));
const {pipeline}=require('node:stream');
const sh=(...parts)=>path.join(atelier,...parts);
const dst=sh('library','mon');fs.mkdirSync(dst,{recursive:true});
const spec=require('./species.json');
const version=crypto.createHash('sha256').update(fs.readFileSync(__filename)).update(fs.readFileSync(path.join(__dirname,'render.js'))).digest('hex');
const site=http.createServer((req,res)=>{
  const u=new URL(req.url,'http://localhost').pathname;
  if(u==='/'){
    res.setHeader('content-type','text/html');res.end('<script type="importmap">'+JSON.stringify({imports:{three:'/three/build/three.module.js','three/addons/':'/three/examples/jsm/'}})+'</script><script type="module" src="/render.js"></script>');return;
  }
  let file;
  if(u==='/render.js')file=path.join(__dirname,'render.js');
  else if(/^\/mesh\/\d+\.glb$/.test(u))file=sh('meshes',path.basename(u));
  else if(u.startsWith('/three/'))file=path.join(deps,u.slice(1));
  if(!file||!fs.existsSync(file)){res.writeHead(404);res.end();return;}
  res.setHeader('content-type',({'.js':'text/javascript','.wasm':'application/wasm','.glb':'model/gltf-binary'})[path.extname(file)]||'application/octet-stream');
  pipeline(fs.createReadStream(file),res,()=>{});
});
async function photograph() {
  await new Promise(done=>site.listen(0,'127.0.0.1',done));
  const browser=await chromium.launch({executablePath:process.env.CHROME_PATH||'/Applications/Google Chrome.app/Contents/MacOS/Google Chrome',headless:true,
    args:['--use-angle=metal','--allow-file-access-from-files','--disable-background-timer-throttling']});
  try{
    const page=await browser.newPage();page.on('pageerror',e=>console.error('WebGL',e.message));
    await page.goto('http://127.0.0.1:'+site.address().port);
    await page.waitForFunction(()=>window.atelierReady);
    let pending=process.argv.slice(2);if(!pending.length)pending=Object.keys(spec);
    for(const id of pending){
      const save=name=>path.join(dst,id+name);
      if(fs.existsSync(save('.json')) && fs.existsSync(save('.png')) && fs.existsSync(save('-face.png')) &&
          JSON.parse(fs.readFileSync(save('.json'))).version===version)continue;
      try{
        const o=await page.evaluate(({id,dex})=>window.renderCreature(id,dex),{id,dex:spec[id].dex});
        const compress=buf=>sharp(buf).png({palette:true,colours:224,effort:4,dither:.36});
        const portrait=await sharp(Buffer.from(o.portrait,'base64')).trim({background:'#00000000',threshold:8}).toBuffer();
        await Promise.all([compress(portrait).toFile(save('-face.png')),compress(Buffer.from(o.frames,'base64')).toFile(save('.png'))]);
        fs.writeFileSync(save('.json'),JSON.stringify({version,walk:o.walk,idle:o.idle,side:o.side,size:o.size}));
        console.log(id,o.walk,o.idle);
      } catch(e){console.error(id,e.message);process.exitCode=1;}
    }
  } finally{await browser.close();site.close();}
}
photograph().catch(e=>{console.error(e);site.close();process.exitCode=1;});
