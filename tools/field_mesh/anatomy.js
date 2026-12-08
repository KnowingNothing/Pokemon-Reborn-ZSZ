// Labels refer to anatomical joint names or a specific indexed glTF primitive.
// Skin weights keep a tail ember, mane or fin attached through every action.
const tissueJoint = {
  ears: /ear|feeler|ribbon/, tail: /tail|feeler/, wings: /wing|arm|feather/,
  fins: /fin|tail|flipper|feeler/, tendrils: /tail|feeler|vine|hair|tentacle/,
  foliage: /leaf|flower|grass|bulb|petal|feeler/, rigid: /magnet|horn|hand/
};
const channel = {fire:1,water:2,charge:3,crystal:4,mist:5,heat:6,ring:7};
function skinShare(m,i,pattern) {
  const a=m.geometry.attributes;
  if(!m.skeleton||!a.skinIndex||!pattern)return 0;
  let weight=0;
  for(let k=0;k<4;k++){
    const w=a.skinWeight.getComponent(i,k);
    if(w && pattern.test(m.skeleton.bones[a.skinIndex.getComponent(i,k)].name.toLowerCase()))weight+=w;
  }
  return weight;
}
function partMap(m,index,start,count,anatomy,rest,base,size){
  const labels=anatomy.surfaces, masks=[], masksByBone=[],regions=[];
  for(const [label,group] of Object.entries(labels)){
    if(label.endsWith('Region')){regions.push([channel[label.replace('Region','')],group]);continue;}
    if(Array.isArray(group) && group.includes(index))masks.push(channel[label]);
    if(typeof group==='string')masksByBone.push([channel[label.replace('Joint','')],new RegExp(group)]);
  }
  m.updateWorldMatrix(true,false);m.skeleton?.update();
  let low=Infinity,high=-Infinity;
  for(let i=0;i<count;i++){
    m.getVertexPosition(i,fieldV).applyMatrix4(m.matrixWorld);
    fieldV.toArray(rest,(start+i)*3);
    low=Math.min(low,fieldV.y);high=Math.max(high,fieldV.y);
  }
  const named=m.skeleton?.bones.some(b=>tissueJoint[anatomy.tissue].test(b.name.toLowerCase()));
  return Array.from({length:count},(_,i)=>{
    const j=(start+i)*3,h=(rest[j+1]-base.min.y)/size.y;
    const x=(rest[j]-base.min.x)/size.x-.5,z=(rest[j+2]-base.min.z)/size.z-.5;
    let fx=masks[0]||0,weight=fx?.16+.84*smooth(0,.97,(rest[j+1]-low)/Math.max(.0001,high-low)):0;
    for(const [kind,bone] of masksByBone){
      const influence=skinShare(m,i,bone);if(influence>weight){fx=kind;weight=influence;}
    }
    for(const [kind,boxes] of regions){
      if(boxes.some(([mi,x0,y0,z0,x1,y1,z1])=>mi===index && x+.5>=x0 && x+.5<=x1 && h>=y0 && h<=y1 && z+.5>=z0 && z+.5<=z1)){
        fx=kind;weight=.82;
      }
    }
    let soft=skinShare(m,i,tissueJoint[anatomy.tissue]);
    if(!m.isSkinnedMesh || !named){
      soft=anatomy.tissue==='tail'||anatomy.tissue==='fins'?smooth(.12,.48,-z):
           anatomy.tissue==='wings'?smooth(.15,.48,Math.abs(x)):smooth(.64,.95,h);
    }
    const sole=skinShare(m,i,/toe|foot|paw|ankle/);
    return {fx,weight,soft,sole,h,x,z};
  });
}
function plantedPose(v,rest,j,w,size,t,tissue) {
  v.fromArray(rest,j);
  // Both soles and toe-weighted vertices retain the exact standing position.
  const upper=smooth(.15,.48,w.h)*(1-smooth(.02,.6,w.sole));
  if(!upper)return;
  const breath=Math.sin(t*2*Math.PI),lag=Math.sin(t*2*Math.PI-.52);
  const ribs=Math.exp(-12*(w.h-.55)**2);
  v.x+=size.x*w.x*ribs*.055*breath*upper;
  v.y+=size.y*(.014*breath+.004*lag)*upper;
  v.z+=size.z*(w.z*ribs*.043+.009)*breath*upper;
  const tip=w.soft*upper,side=w.x<0?-1:1,accent=tissue==='rigid'?.28:1;
  const ripple=Math.sin(t*2*Math.PI+(side<0?.7:0)-1.8*w.z)*tip*accent;
  v.x+=size.y*ripple*(tissue==='tail'?.035:.009);
  v.z+=size.y*ripple*(tissue==='ears'?.019:.014);
  v.y+=size.y*ripple*(tissue==='wings'?.032:.009);
}
// Partition a mane along its actual skinned footprint. During play its old
// triangles are invisible; the grouped vertices locate moving heat sources.
function fireSources(parts,rest,id) {
  const indices=[];parts.forEach((p,i)=>{if(p.fx===1)indices.push(i);});
  if(!indices.length)return;
  const count=({moltres:9,ponyta:7,cyndaquil:3,quilava:3,typhlosion:5})[id]||1;
  const xyz=i=>[rest[3*i],rest[3*i+1]*.46,rest[3*i+2]];
  const distance=(p,c)=>p.reduce((s,k,j)=>s+(k-c[j])**2,0);
  const coords=indices.map(xyz),centres=[coords[0]];
  while(centres.length<count){
    let best=0,score=-1;
    coords.forEach((p,i)=>{const d=Math.min(...centres.map(c=>distance(p,c)));if(d>score){score=d;best=i;}});
    centres.push(coords[best]);
  }
  for(let step=0;step<7;step++){
    const sums=centres.map(()=>[0,0,0,0]);
    coords.forEach((p,i)=>{
      let group=0,best=Infinity;
      centres.forEach((c,j)=>{const d=distance(p,c);if(d<best){group=j;best=d;}});
      parts[indices[i]].emitter=group;
      for(let k=0;k<3;k++)sums[group][k]+=p[k];
      sums[group][3]++;
    });
    sums.forEach((p,j)=>{if(p[3])centres[j]=p.slice(0,3).map(v=>v/p[3]);});
  }
}
