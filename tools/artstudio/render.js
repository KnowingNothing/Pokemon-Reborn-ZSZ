// Offline orthographic sprite photography. One camera scale covers the entire walk cycle.
import * as T from 'three';
import {clips as poses,movement,skeleton,celMaterials,ink} from './creature-motion.js';
import {GLTFLoader} from 'three/addons/loaders/GLTFLoader.js';
import {DRACOLoader} from 'three/addons/loaders/DRACOLoader.js';
import {KTX2Loader} from 'three/addons/loaders/KTX2Loader.js';
import {MeshoptDecoder} from 'three/addons/libs/meshopt_decoder.module.js';
const renderer = new T.WebGLRenderer({alpha:true, antialias:true, preserveDrawingBuffer:true, powerPreference:'high-performance'});
renderer.setClearColor(0,0);
renderer.outputColorSpace=T.SRGBColorSpace;
const draco=new DRACOLoader().setDecoderPath('/three/examples/jsm/libs/draco/gltf/');
const ktx=new KTX2Loader().setTranscoderPath('/three/examples/jsm/libs/basis/').detectSupport(renderer);
const loader=new GLTFLoader().setDRACOLoader(draco).setMeshoptDecoder(MeshoptDecoder).setKTX2Loader(ktx);
const camera=new T.OrthographicCamera();
const scene=new T.Scene();
scene.add(new T.HemisphereLight(0xfffcf7,0xc6cada,1.06));
function light(color,power,x,y,z) { const l=new T.DirectionalLight(color,power); l.position.set(x,y,z);scene.add(l); }
light(0xfff1d8,1.35,-4,7,5); light(0xe6f2ff,0.20,4,3,-3);
// Pose even models supplied without a walk clip. Animate actual joints in their
// bind axes; the camera can see the far legs crossing from the reverse view.
function restPose(root,id) {
  // Some bind poses extend both arms horizontally. Pose the shoulder relative
  // to gravity before sampling the gait, using the actual elbow as its target.
  const skip=new Set(['articuno','moltres','zapdos','lugia','hooh','yveltal','pidgeot','spearow','crobat','latias','latios','rayquaza']);
  root.updateMatrixWorld(true);
  root.traverse(b=>{
    if(!b.isBone || skip.has(id))return;
    const n=b.name.toLowerCase().replace(/[^a-z]/g,'');
    if(!/^(l|r|left|right)(arm|upperarm)$/.test(n))return;
    const elbow=b.children.find(c=>c.isBone && /forearm|lowerarm|elbow|arm2/i.test(c.name)) || b.children.find(c=>c.isBone);
    if(!elbow)return;
    const arm=elbow.getWorldPosition(new T.Vector3()).sub(b.getWorldPosition(new T.Vector3())).normalize();
    if(Math.abs(arm.x)<.64 || arm.y<-.57)return;
    const desired=new T.Vector3(Math.sign(arm.x)*.42,-.89,.14).normalize();
    const worldQ=b.parent.getWorldQuaternion(new T.Quaternion());
    const bend=new T.Quaternion().setFromUnitVectors(arm,desired);
    b.quaternion.premultiply(worldQ.clone().invert().multiply(bend).multiply(worldQ));
    b.updateMatrixWorld(true);
  });
}
function gatherVines(root) {
  const b=poseBounds(root),c=b.getCenter(new T.Vector3()),s=b.getSize(new T.Vector3());
  root.traverse(m=>{
    if(!m.isMesh)return;
    const a=m.geometry.attributes.position;
    const inv=m.matrixWorld.clone().invert(),v=new T.Vector3();
    for(let i=0;i<a.count;i++){
      v.fromBufferAttribute(a,i).applyMatrix4(m.matrixWorld);
      const d=Math.abs(v.x-c.x)-s.y*.37;
      if(d<=0)continue;
      const side=Math.sign(v.x-c.x),t=d/(s.x*.5-s.y*.37);
      v.x=c.x+side*(s.y*.37+d*Math.cos(t*1.17));
      v.y-=Math.sin(t*1.17)*d*.72;v.z+=Math.sin(t*Math.PI)*s.z*.14;
      v.applyMatrix4(inv);a.setXYZ(i,v.x,v.y,v.z);
    }
    a.needsUpdate=true;m.geometry.computeVertexNormals();m.geometry.computeBoundingBox();m.geometry.computeBoundingSphere();
  });
}
function poseBounds(root) {
  const bounds=new T.Box3();
  root.updateMatrixWorld(true);
  root.traverse(o=>{
    if (!o.isMesh || !o.visible) return;
    if (o.isSkinnedMesh) o.skeleton.update();
    o.computeBoundingBox?.();
    if (o.boundingBox) bounds.union(o.boundingBox.clone().applyMatrix4(o.matrixWorld));
    else {
      if (!o.geometry.boundingBox) o.geometry.computeBoundingBox();
      bounds.union(o.geometry.boundingBox.clone().applyMatrix4(o.matrixWorld));
    }
  });
  return bounds;
}
// A coiled body is measured along its joint chain in the neutral pose.
// The two Onix jaw branches share the last head segment; count it once.
function bodyLength(root,id) {
  const range=(stem,n)=>Array.from({length:n},(_,i)=>stem+(i+1));
  let route;
  switch(id){
    case 'arbok': route=[...range('Tail',11).reverse(),...range('Spine',9),'Neck','Head']; break;
    case 'gyarados': route=[...range('Tail',9).reverse(),'Hips',...range('Spine',5),'Neck','Head']; break;
    case 'rayquaza': route=[...range('Tail',15).reverse(),'Hips','Waist',...range('Spine',2),'Neck1','Neck2','Head']; break;
    case 'onix': route=Array.from({length:15},(_,i)=>'Bone'+String(i+1).padStart(3,'0')+'_0'+i); break;
    default: return null;
  }
  root.updateMatrixWorld(true);
  const joints=route.map(name=>{
    const joint=root.getObjectByName(name);
    if(!joint)throw Error(id+' missing measurement joint '+name);
    return joint.getWorldPosition(new T.Vector3());
  });
  const segments=joints.slice(1).map((p,i)=>p.distanceTo(joints[i]));
  // Half an end segment covers the tips beyond the first and last pivots.
  return segments.reduce((a,b)=>a+b,0)+(segments[0]+segments.at(-1))*.5;
}
function specials(root,id,b) {
  const s=b.getSize(new T.Vector3()),c=b.getCenter(new T.Vector3());
  const group=new T.Group(); scene.add(group);
  function hoop(color,y,r,thick) {
    const mesh=new T.Mesh(new T.TorusGeometry(r,thick,8,58),new T.MeshStandardMaterial({color,roughness:.5,metalness:.26}));
    mesh.rotation.x=Math.PI/2;mesh.position.set(c.x,y,c.z);group.add(mesh);
  }
  if (id==='tangrowth_pulse') {
    const r=Math.min(s.x,s.z)*.51;
    hoop(0x533d70,b.min.y+s.y*.25,r,r*.105);hoop(0x89739d,b.min.y+s.y*.65,r*.91,r*.09);
    for(let i=0;i<5;i++) {
      const a=i*Math.PI*.4,p=new T.Mesh(new T.CapsuleGeometry(r*.072,s.y*.32,4,8),new T.MeshStandardMaterial({color:0x77658c}));
      p.position.set(c.x+r*.94*Math.sin(a),b.min.y+s.y*.44,c.z+r*.94*Math.cos(a));group.add(p);
      const lamp=new T.Mesh(new T.SphereGeometry(r*.11,12,8),new T.MeshStandardMaterial({color:0xff477b,emissive:0x8c1843}));
      lamp.position.copy(p.position);group.add(lamp);
    }
  } else if (id==='zarude') {
    const joint=pattern=>{let match;root.traverse(o=>{if(o.isBone && pattern.test(o.name))match=o;});return match?.getWorldPosition(new T.Vector3());};
    const neck=joint(/^Neck1_/i),left=joint(/^LShoulder_/i),right=joint(/^RShoulder_/i);
    if(neck && left && right) {
      const width=left.distanceTo(right);
      group.position.copy(neck);
      const cloth=new T.MeshStandardMaterial({color:0xb84463,side:T.DoubleSide});
      const ring=new T.Mesh(new T.TorusGeometry(width*.43,width*.115,9,40),cloth);
      ring.rotation.x=Math.PI*.5;group.add(ring);
      const bib=new T.Shape();bib.moveTo(-width*.38,0);bib.lineTo(width*.43,-width*.06);
      bib.lineTo(width*.24,-width*.67);bib.lineTo(width*.13,-width*.58);bib.lineTo(-width*.1,-width*.82);bib.closePath();
      const tail=new T.Mesh(new T.ShapeGeometry(bib),cloth);
      tail.position.z=width*.36;tail.rotation.x=-.32;group.add(tail);
    }
  }
  return group;
}
function touchesFrame(ctx,side,count,label) {
  const width=side*count,rows=4;
  const bytes=ctx.getImageData(0,0,width,rows*side).data;
  const opaque=(x,y)=>bytes[(y*width+x)*4+3]>35;
  for(let d=0;d<rows;d++)for(let frame=0;frame<count;frame++){
    const left=side*frame,top=side*d,right=left+side-1,bottom=top+side-1;
    let solid=0;
    for(let y=2;y<side && solid<5;y+=3){
      for(let x=2;x<side && solid<5;x+=3)if(opaque(left+x,top+y))solid++;
    }
    if(solid<5)throw Error(label+' has an empty cel in direction '+d+' frame '+frame);
    for(let i=0;i<side;i++){
      if(opaque(left+i,top+1)||opaque(left+i,bottom-1)||opaque(left+1,top+i)||opaque(right-1,top+i))return true;
    }
  }
  return false;
}
window.renderCreature=async function(id,dex,dm,counts) {
  const asset=await loader.loadAsync('/mesh/'+dex+'.glb'),root=asset.scene;
  scene.add(root);
  root.traverse(o=>{
    // Skeletons with root motion can leave the rest-pose bounding sphere.
    // Every mesh in this offline scene belongs to the one subject in frame.
    if(o.isMesh)o.frustumCulled=false;
    for(const m of [o.material].flat().filter(Boolean)){
      if(!m.isMeshStandardMaterial)continue;
      m.metalness=0;m.roughness=.83;if('specularIntensity' in m)m.specularIntensity=.20;
    }
  });
  const clips=asset.animations;
  const find=(words)=>words.map(w=>clips.find(c=>w.test(c.name))).find(Boolean);
  const idle=find([/battle.?wait/i,/defaultwait/i,/wait/i,/idle/i,/stand/i]);
  const neutral=idle || (id==='pikachu'?clips[0]:undefined);
  const walk=find([/walk/i,/run/i,/move/i,/locomotion/i]);
  const mixer=new T.AnimationMixer(root);
  const action=(clip)=>{mixer.stopAllAction();if(clip) mixer.clipAction(clip).reset().play();};
  action(neutral);mixer.setTime((idle?.duration||0)*.12);
  restPose(root,id);
  if(id.startsWith('tangrowth'))gatherVines(root);
  const baseBounds=poseBounds(root);
  const length=bodyLength(root,id);
  const gait=skeleton(root,id);
  let rigged=false;root.traverse(o=>{if(o.isSkinnedMesh)rigged=true;});
  const shade=celMaterials(root,id,baseBounds,rigged && gait.joints>=5);
  const bounds=baseBounds.clone();
  const deco=specials(root,id,bounds);
  const size=bounds.getSize(new T.Vector3());
  const radius=Math.max(size.x,size.y,size.z)||1;
  function shot(angle,portrait,poseBox=bounds,padding=1) {
    // Imported clips can move their rig a considerable distance from its rest
    // origin. Follow the body, keeping the same neutral lens across its poses.
    const focus=poseBox.getCenter(new T.Vector3()),extent=poseBox.getSize(new T.Vector3());
    const distance=Math.max(radius,extent.x,extent.y,extent.z)*4;
    const elev=portrait?.13:(id==='arceus'?.26:.42);
    const eye=new T.Vector3(Math.sin(angle)*Math.cos(elev),Math.sin(elev),Math.cos(angle)*Math.cos(elev));
    camera.position.copy(focus).addScaledVector(eye,distance);
    camera.up.set(0,1,0);camera.lookAt(focus);
    camera.updateMatrixWorld(true);
    const right=new T.Vector3().setFromMatrixColumn(camera.matrixWorld,0),up=new T.Vector3().setFromMatrixColumn(camera.matrixWorld,1);
    // Bound an articulated volume at this angle. Later packing removes the fixed margin across poses.
    const fit=(v,s)=>Math.abs(v.x)*s.x+Math.abs(v.y)*s.y+Math.abs(v.z)*s.z;
    const rest=Math.max(fit(up,size),fit(right,size),.01)*(portrait?1.10:1.49);
    const reach=Math.max(fit(up,extent),fit(right,extent))*(portrait?1.06:1.18);
    const diameter=Math.max(rest,reach)*padding;
    camera.left=camera.bottom=-diameter/2;camera.right=camera.top=diameter/2;
    camera.near=radius*.01;camera.far=distance*2.25;camera.updateProjectionMatrix();
    renderer.render(scene,camera);
    return diameter;
  }
  renderer.setSize(832,832,false);shot(.41,true);
  const portrait=ink(renderer.domElement,2.5).toDataURL('image/png').split(',')[1];
  // The small atlas registers footsteps, lighting and physical size. The
  // colour image comes straight from the mesh at the Retina camera density.
  const side=208,detailSide=Math.max(320,Math.min(1024,Math.ceil(dm*28.8/64)*64));
  const perPage=Math.min(8,Math.floor(4096/detailSide));
  const atlases={},lens={},pages={};
  const origin=root.position.clone(),unit=size.y||radius;
  const native={idle,walk,run:find([/run/i]),strike:find([/buturi|physical|fight_b|attack01/i]),
    beam:find([/tokusyu|special|fight_d|impactrueno/i]),burst:find([/roar|appeal|fight_d/i]),hurt:find([/damage|hitreact/i])};
  renderer.setSize(detailSide,detailSide,false);
  for(const kind of poses){
    const count=counts[kind],loop=['walk','idle','run'].includes(kind),clip=native[kind];
    const atlas=document.createElement('canvas');atlas.width=side*count;atlas.height=side*4;
    const ctx=atlas.getContext('2d',{willReadFrequently:true});
    lens[kind]=[];pages[kind]=[[],[],[],[]];
    for(let padding=1;;padding*=1.30){
      ctx.clearRect(0,0,atlas.width,atlas.height);
      for(let d=0;d<4;d++){
        action(clip||neutral);mixer.setTime((idle?.duration||0)*.12);
        root.position.copy(origin);
        for(let first=0;first<count;first+=perPage){
          const n=Math.min(perPage,count-first), source=document.createElement('canvas');
          source.width=detailSide*n;source.height=detailSide;
          const capture=source.getContext('2d');
          for(let i=0;i<n;i++){
            const phase=first+i,t=phase/(loop?count:count-1),p=movement(kind,t);
            if(clip)mixer.setTime(Math.min(clip.duration-.0001,clip.duration*t));
            else gait(p);
            shade(p);
            root.position.y=origin.y+unit*(p.lift+(kind==='idle'?.011*p.breath:0));
            root.updateMatrixWorld(true);
            lens[kind][d*count+phase]=shot([.15,Math.PI*.39,-Math.PI*.39,Math.PI-.16][d],false,poseBounds(root),padding);
            capture.drawImage(renderer.domElement,i*detailSide,0);
          }
          const inked=ink(source,1.1+detailSide*.0015);
          ctx.imageSmoothingQuality='high';
          ctx.drawImage(inked,first*side,d*side,n*side,side);
          // Trim each page to a common cel rectangle before shipping it to
          // the GPU. Keep the origin so even an off-centre hit registers.
          const raw=ctx.getImageData(first*side,d*side,n*side,side).data;
          let l=side,t=side,r=0,b=0;
          for(let y=0;y<side;y++)for(let x=0;x<n*side;x++){
            if(raw[(y*n*side+x)*4+3]<3)continue;
            const local=x%side;l=Math.min(l,local);r=Math.max(r,local+1);t=Math.min(t,y);b=Math.max(b,y+1);
          }
          if(r<=l)throw Error(id+'/'+kind+' empty detail page');
          const ratio=detailSide/side;
          l=Math.max(0,Math.floor(l*ratio)-4);t=Math.max(0,Math.floor(t*ratio)-4);
          r=Math.min(detailSide,Math.ceil(r*ratio)+4);b=Math.min(detailSide,Math.ceil(b*ratio)+4);
          const w=r-l,h=b-t,strip=document.createElement('canvas');
          strip.width=n*w;strip.height=h;
          const dst=strip.getContext('2d');
          for(let i=0;i<n;i++)dst.drawImage(inked,i*detailSide+l,t,w,h,i*w,0,w,h);
          const page=first/perPage;
          pages[kind][d][page]=[l,t,w,h];
          // Only one cropped texture crosses the browser boundary at a time.
          await window.saveDetail(kind,d,page,strip.toDataURL('image/png').split(',')[1]);
          source.width=inked.width=strip.width=1;
        }
      }
      if(!touchesFrame(ctx,side,count,id+' '+kind))break;
      if(padding>2.5)throw Error(id+' '+kind+' exceeded the camera after reframing');
    }
    atlases[kind]=atlas.toDataURL('image/png').split(',')[1];
    atlas.width=1;
  }
  scene.remove(root,deco);mixer.uncacheRoot(root);
  const drop=new Set();
  for(const tree of [root,deco]) tree.traverse(o=>{if(o.geometry) drop.add(o.geometry); for(const m of [o.material].flat().filter(Boolean)) {
    drop.add(m);for(const tex of Object.values(m))if(tex?.isTexture) drop.add(tex);
  }});
  for(const o of drop)o.dispose();
  return {portrait,atlases,lens,length,detail:{side:detailSide,perPage,pages},walk:walk?.name||'studio gait',idle:idle?.name||'rest',size:size.toArray(),side};
};
window.atelierReady=true;
