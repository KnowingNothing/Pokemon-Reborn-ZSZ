// Offline orthographic sprite photography. One camera scale covers the entire walk cycle.
import * as T from 'three';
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
scene.add(new T.HemisphereLight(0xfff9f4,0xb6c3de,1.72));
function light(color,power,x,y,z) { const l=new T.DirectionalLight(color,power); l.position.set(x,y,z);scene.add(l); }
light(0xfff1d8,1.65,-4,7,5); light(0xe6f2ff,0.85,4,3,-3);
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
function fieldGait(root) {
  const joints=[];
  root.traverse(b=>{
    if (!b.isBone) return;
    const n=b.name.toLowerCase().replace(/^[^a-z]+/,'').replace(/[^a-z0-9]/g,'');
    const side=/^(l(?!ower)|left)/.test(n)?1:/^(r(?!oot)|right)/.test(n)?-1:0;
    let axis='x',gain=0,delay=0;
    if(side && /thigh|upperleg|upleg|hindleg|hip|frontleg/.test(n))gain=.26;
    else if(side && /shoulder|upperarm|^(l|r)arm\d*$/.test(n))gain=-.21;
    else if(side && /wing(1|a|base)?\d*$/.test(n)){axis='z';gain=.20;}
    else if(/tail(0?1|a)[0-9]*$/.test(n)){axis='y';gain=.12;delay=.8;}
    else if(/^neck(0?1)?\d*$/.test(n)){gain=.045;delay=1.2;}
    if(gain) joints.push({b,q:b.quaternion.clone(),axis,gain:gain*(side||1),delay});
  });
  const start=root.quaternion.clone(),a=new T.Quaternion();
  return phase=>{
    if(!joints.length)root.quaternion.copy(start).multiply(a.setFromAxisAngle(new T.Vector3(0,0,1),.052*Math.sin(phase)));
    for(const j of joints){
      const axis=j.axis==='x'?new T.Vector3(1,0,0):j.axis==='z'?new T.Vector3(0,0,1):new T.Vector3(0,1,0);
      j.b.quaternion.copy(j.q).multiply(a.setFromAxisAngle(axis,j.gain*Math.sin(phase+j.delay)));
    }
  };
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
window.renderCreature=async function(id,dex) {
  const asset=await loader.loadAsync('/mesh/'+dex+'.glb'),root=asset.scene;
  scene.add(root);
  root.traverse(o=>{
    for(const m of [o.material].flat().filter(Boolean)){
      if(!m.isMeshStandardMaterial)continue;
      m.metalness=0;m.roughness=.83;if('specularIntensity' in m)m.specularIntensity=.20;
    }
  });
  const clips=asset.animations;
  const find=(words)=>words.map(w=>clips.find(c=>w.test(c.name))).find(Boolean);
  const idle=find([/battle.?wait/i,/idle/i,/wait/i,/stand/i]) || (id==='pikachu'?clips[0]:undefined);
  const walk=find([/walk/i,/run/i,/move/i,/locomotion/i]);
  const mixer=new T.AnimationMixer(root);
  const action=(clip)=>{mixer.stopAllAction();if(clip) mixer.clipAction(clip).reset().play();};
  action(idle);mixer.setTime((idle?.duration||0)*.12);
  restPose(root,id);
  if(id.startsWith('tangrowth'))gatherVines(root);
  const gait=fieldGait(root);
  const stride=f=>walk?mixer.setTime(f*walk.duration):gait(f*Math.PI*2);
  if(walk)action(walk);
  const bounds=new T.Box3();
  for(const f of [.05,.30,.55,.80]) {stride(f);bounds.union(poseBounds(root));}
  if(!walk)gait(0);
  if(walk){action(idle);mixer.setTime((idle?.duration||0)*.12);}
  bounds.union(poseBounds(root));
  const deco=specials(root,id,bounds);
  const center=bounds.getCenter(new T.Vector3()),size=bounds.getSize(new T.Vector3());
  const radius=Math.max(size.x,size.y,size.z)||1;
  function shot(angle,portrait) {
    const elev=portrait?.102:.265;
    const eye=new T.Vector3(Math.sin(angle)*Math.cos(elev),Math.sin(elev),Math.cos(angle)*Math.cos(elev));
    camera.position.copy(center).addScaledVector(eye,radius*4);
    camera.up.set(0,1,0);camera.lookAt(center);
    camera.updateMatrixWorld(true);
    const right=new T.Vector3().setFromMatrixColumn(camera.matrixWorld,0),up=new T.Vector3().setFromMatrixColumn(camera.matrixWorld,1);
    // Bound an articulated volume at this angle. Later packing removes the fixed margin across poses.
    const fit=(v)=>Math.abs(v.x)*size.x+Math.abs(v.y)*size.y+Math.abs(v.z)*size.z;
    const diameter=Math.max(fit(up),fit(right),.01)*1.028;
    camera.left=camera.bottom=-diameter/2;camera.right=camera.top=diameter/2;
    camera.near=radius*.01;camera.far=radius*9;camera.updateProjectionMatrix();
    renderer.render(scene,camera);
  }
  renderer.setSize(832,832,false);shot(.41,true);
  const portrait=renderer.domElement.toDataURL('image/png').split(',')[1];
  const side=280,atlas=document.createElement('canvas');atlas.width=side*4;atlas.height=side*4;
  const ctx=atlas.getContext('2d');renderer.setSize(side,side,false);
  if(walk)action(walk);
  for(let d=0;d<4;d++) for(let phase=0;phase<4;phase++) {
    const t=[.05,.3,.55,.8][phase];
    stride(t);root.updateMatrixWorld(true);
    shot([.12,Math.PI*.51,-Math.PI*.51,Math.PI-.12][d],false);
    ctx.drawImage(renderer.domElement,phase*side,d*side);
  }
  const frames=atlas.toDataURL('image/png').split(',')[1];
  scene.remove(root,deco);mixer.uncacheRoot(root);
  const drop=new Set();
  for(const tree of [root,deco]) tree.traverse(o=>{if(o.geometry) drop.add(o.geometry); for(const m of [o.material].flat().filter(Boolean)) {
    drop.add(m);for(const tex of Object.values(m))if(tex?.isTexture) drop.add(tex);
  }});
  for(const o of drop)o.dispose();
  return {portrait,frames,walk:walk?.name||'studio gait',idle:idle?.name||'rest',size:size.toArray(),side};
};
window.atelierReady=true;
