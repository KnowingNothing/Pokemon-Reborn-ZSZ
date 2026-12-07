// Store independently seekable RGBA pages. mkxp can upload these bytes directly
// without indexing every cel or decoding PNG filters on the animation thread.
const fs=require('node:fs'), path=require('node:path'), zlib=require('node:zlib');
const {promisify}=require('node:util');
const sharp=require(path.join(__dirname,'../build/retina/npm/node_modules/sharp'));
const compress=promisify(zlib.deflate);
const [gallery,destination]=process.argv.slice(2);

function* sheets(folder) {
  const entries=fs.readdirSync(path.join(gallery,folder),{withFileTypes:true});
  for(const entry of entries.sort((a,b)=>a.name.localeCompare(b.name,'en'))){
    const name=folder+'/'+entry.name;
    if(entry.isDirectory())yield* sheets(name);
    else if(name.endsWith('.png'))yield name;
  }
}
async function encode(name) {
  const {data,info}=await sharp(path.join(gallery,name)).ensureAlpha().raw().toBuffer({resolveWithObject:true});
  if(info.channels!==4)throw Error('Expected an RGBA page: '+name);
  return {name,width:info.width,height:info.height,bytes:await compress(data,{level:1})};
}
async function main() {
  const names=[...sheets('rig'),...sheets('detail')];
  if(!names.length)throw Error('Empty field art library');
  const file=fs.openSync(path.join(destination,'textures.pack'),'wx');
  const table=Object.create(null);
  let offset=0;
  try {
    for(let first=0;first<names.length;first+=6){
      const pages=await Promise.all(names.slice(first,first+6).map(encode));
      for(const {name,width,height,bytes} of pages){
        fs.appendFileSync(file,bytes);
        table[name.slice(0,-4)]=[offset,bytes.length,width,height];
        offset+=bytes.length;
      }
      if((first+6)%3000===0)console.log('Packed '+(first+6)+' / '+names.length+' texture pages.');
    }
  } finally { fs.closeSync(file); }
  fs.writeFileSync(path.join(destination,'textures.json'),JSON.stringify(table));
  console.log('Packed '+names.length+' field texture pages, '+offset+' bytes.');
}
main().catch(error=>{console.error(error);process.exitCode=1;});
