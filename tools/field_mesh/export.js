// Appended to the studio ES module by build.cjs so photography and live geometry
// share the same loader, neutral rig, vine dressing and story-specific accessories.
const fieldV=new T.Vector3(), fieldTint=new T.Color();
const clipNames=['idle','walk','run','strike','beam','burst','hurt','greet','dodge'];
const swimmers=new Set('lapras popplio dewgong seel goldeen lanturn kyogre vaporeon'.split(' '));
const fliers=new Set('articuno moltres zapdos lugia hooh yveltal pidgeot spearow crobat latias latios butterfree beedrill beautifly'.split(' '));
const coils=new Set('arbok gyarados rayquaza onix dratini dragonair ekans'.split(' '));
const smooth=(a,b,x)=>T.MathUtils.smoothstep(x,a,b);
function loosePose(v,b,s,p,id) {
  const x=(v.x-b.min.x)/s.x*2-1, y=(v.y-b.min.y)/s.y, z=(v.z-b.min.z)/s.z;
  const side=Math.sign(x), rim=Math.abs(x), foot=1-smooth(.14,.59,y),head=smooth(.4,.92,y);
  const leg=side*(1-2*smooth(.33,.67,z)), h=s.y;
  if(fliers.has(id)){
    v.y+=h*rim*rim*Math.sin(p.cycle-.55*rim)*(.11+(p.stride?.16:0));
    v.z-=h*rim*rim*Math.cos(p.cycle-.55*rim)*.07;
  } else if(swimmers.has(id)){
    const paddle=side*Math.sin(p.cycle-2*z),stroke=(p.stride?.17:.025)*rim*foot;
    v.z+=h*stroke*paddle;v.y+=h*stroke*(.35+.32*Math.cos(p.cycle-2*z));
    v.x+=h*.025*Math.sin(p.cycle-1.4*z)*(head+foot);
  } else if(coils.has(id)){
    v.x+=h*(p.stride?.095:.033)*Math.sin(p.cycle-4*z)*(1-head*.75);
  } else {
    v.z+=h*p.step*leg*foot*.21;v.y+=h*Math.max(0,p.step*leg)*foot*.11;
  }
  v.z+=h*(p.drive*.16-p.pain*.095+p.joy*.065)*head;
  v.y+=h*(p.drive*.055+p.joy*.065-p.aim*.045)*head;
  v.x+=h*(p.pain*.047+side*rim*(p.flare*.09+p.aim*.035))*head;
  v.y+=h*p.flare*.09*rim*head;
}
// Keep the familiar tall ears while giving the chibi trainer a visibly larger
// face. Move the cheek, mouth, eye and ear skins together in every action.
function chibiPikachu(pos,parts){
  let cx=0,cy=0,cz=0,count=0;
  for(let i=0;i<parts.length;i++){
    if(parts[i].skull<.72)continue;
    cx+=pos[3*i];cy+=pos[3*i+1];cz+=pos[3*i+2];count++;
  }
  if(!count)throw Error('Pikachu facial rig is missing');
  cx/=count;cy/=count;cz/=count;
  for(let i=0;i<parts.length;i++){
    const {skull,soft:ear}=parts[i],w=smooth(0,.88,skull+ear);
    if(!w)continue;
    const j=3*i,trim=.105*(1-.50*ear);
    pos[j]-=(pos[j]-cx)*trim*w;
    pos[j+1]+=(.046+.027*ear-(pos[j+1]-cy)*trim)*w;
    pos[j+2]-=(pos[j+2]-cz)*trim*w;
  }
}
// Bend the long flying body along two tangent arcs. Arc length is
// preserved down the spine and the second arc brings the muzzle forward.
function skySerpent(pos){
  const pivot=-.90,mid=1.40,k=.66,q=.45,top=k*mid,level=.16,release=(top-level)/q;
  const yMid=(1-Math.cos(top))/k,zMid=Math.sin(top)/k;
  for(let j=0;j<pos.length;j+=3){
    const length=pos[j+2]-pivot;if(length<=0)continue;
    let angle=k*length,y,z;
    if(length<=mid){y=(1-Math.cos(angle))/k;z=Math.sin(angle)/k;}
    else{
      const d=length-mid;angle=top-q*Math.min(d,release);
      const tip=Math.max(0,d-release);
      y=yMid+(Math.cos(angle)-Math.cos(top))/q+tip*Math.sin(angle);
      z=zMid+(Math.sin(top)-Math.sin(angle))/q+tip*Math.cos(angle);
    }
    const dy=pos[j+1]-.30;
    pos[j+1]=.30+y+dy*Math.cos(angle);pos[j+2]=pivot+z-dy*Math.sin(angle);
  }
}
// Many monsters name the wing root "Arm"; long swimmers have no weight-bearing
// stride. Rotate the anatomical chains in world axes with tip and tail lag.
function secondaryRig(root,id){
  const swimming=swimmers.has(id),winged=fliers.has(id),coiled=coils.has(id);
  if(!swimming && !winged && !coiled)return ()=>{};
  const joints=[],delta=new T.Quaternion();
  root.traverse(b=>{
    if(!b.isBone)return;
    const n=b.name.toLowerCase().replace(/_\d+$/,'');
    const side=/^(?:l|left)/.test(n)?1:/^(?:r|right)/.test(n)?-1:0;
    const chain=n.match(/^(tail|spine|neck)(\d*)$/);
    const limb=side && /^(?:left|right|l|r)(?:wing|upperarm|arm|forearm|hand)(\d*)$/.test(n);
    if(!(coiled&&chain) && !((winged||swimming)&&limb))return;
    const inv=b.getWorldQuaternion(new T.Quaternion()).invert();
    const axis=new T.Vector3(0,coiled?1:0,coiled?0:1).applyQuaternion(inv);
    const rest=b.quaternion.clone();joints.push({b,axis,side,chain,rest,fore:/fore|hand/.test(n)});
  });
  return p=>{
    for(const j of joints){
      let a;
      if(coiled && j.chain){
        const order=Number(j.chain[2]||1),tail=j.chain[1]==='tail';
        a=Math.sin(p.cycle+(tail?-1:1)*order*.41)*(p.stride?.09:.043)*(tail?1:.65);
      }else{
        const fall=j.fore?.58:1,delay=j.fore?.8:0;
        a=j.side*fall*(Math.sin(p.cycle-delay)*(p.stride?.41:.22)+.19*p.flare);
      }
      // gait rewrites its bones from bind every sample. Unrecognised joint
      // names need the same reset before adding the secondary rotation.
      if(coiled && j.chain && j.chain[1]==='spine' && Number(j.chain[2])>2)j.b.quaternion.copy(j.rest);
      delta.setFromAxisAngle(j.axis,a);j.b.quaternion.multiply(delta);
    }
  };
}
function encode64(view){
  const u=new Uint8Array(view.buffer,view.byteOffset,view.byteLength),parts=[];
  for(let start=0;start<u.length;start+=16383)parts.push(String.fromCharCode(...u.subarray(start,start+16383)));
  return btoa(parts.join(''));
}
function textureSheet(materials){
  const entries=new Map(),edge=2;
  for(const m of materials){
    const im=m.map?.image||null;if(entries.has(im))continue;
    const ratio=im?Math.min(1,1024/Math.max(im.width,im.height)):1;
    entries.set(im,{w:im?Math.max(1,Math.round(im.width*ratio)):4,h:im?Math.max(1,Math.round(im.height*ratio)):4});
  }
  const rows=[...entries.entries()].sort((a,b)=>b[1].h-a[1].h);
  const width=2**Math.ceil(Math.log2(Math.max(...rows.map(([,p])=>p.w+2*edge),Math.sqrt(rows.reduce((a,[,p])=>a+(p.w+4)*(p.h+4),0)))));
  let x=0,y=0,row=0;
  for(const [,p] of rows){if(x+p.w+4>width){x=0;y+=row;row=0;}p.x=x+edge;p.y=y+edge;x+=p.w+4;row=Math.max(row,p.h+4);}
  const canvas=document.createElement('canvas');canvas.width=width;canvas.height=y+row;
  const ctx=canvas.getContext('2d');
  for(const [im,p] of rows){
    if(im)ctx.drawImage(im,p.x,p.y,p.w,p.h);else{ctx.fillStyle='white';ctx.fillRect(p.x,p.y,p.w,p.h);}
  }
  const wrap=v=>v===T.ClampToEdgeWrapping?1:v===T.MirroredRepeatWrapping?2:0;
  const table=new ArrayBuffer(materials.length*32),f=new Float32Array(table),u=new Uint32Array(table);
  materials.forEach((m,i)=>{
    const p=entries.get(m.map?.image||null),j=i*8;
    f.set([p.x/width,p.y/canvas.height,p.w/width,p.h/canvas.height],j);
    u[j+4]=wrap(m.map?.wrapS);u[j+5]=wrap(m.map?.wrapT);
    u[j+6]=(/eye|iris/i.test((m.map?.name||'')+' '+m.name)?1:0)|(m.side===T.DoubleSide?2:0);
    f[j+7]=Math.min(.55,Math.max(.04,m.alphaTest||.3));
  });
  return {png:canvas.toDataURL('image/png').split(',')[1],table:new Uint8Array(table)};
}
window.exportFieldMesh=async function(id,dex,counts,anatomy){
  const asset=await loader.loadAsync('/mesh/'+dex+'.glb'),root=asset.scene,anims=asset.animations;
  const find=(...words)=>words.map(x=>anims.find(a=>x.test(a.name))).find(Boolean);
  const idle=find(/battle.?wait/i,/defaultwait/i,/idle/i,/stand/i),neutral=idle||(id==='pikachu'?anims[0]:null);
  const mixer=new T.AnimationMixer(root);
  const select=(a,t=0)=>{mixer.stopAllAction();if(a){mixer.clipAction(a).reset().play();mixer.setTime(t*a.duration);}};
  select(neutral,idle?.12:0);restPose(root,id);
  if(id.startsWith('tangrowth'))gatherVines(root);
  const base=poseBounds(root),size=base.getSize(new T.Vector3()),center=base.getCenter(new T.Vector3());
  const deco=specials(root,id,base),items=[],materials=[],indexList=[];
  let vertices=0;
  for(const obj of [root,deco]){
    obj.updateMatrixWorld(true);
    obj.traverseVisible(m=>{
      if(!m.isMesh)return;
      const geo=m.geometry,mat=m.material;
      if(Array.isArray(mat))throw Error('Expected glTF material primitives');
      let mi=materials.indexOf(mat);if(mi<0)mi=materials.push(mat)-1;
      const start=vertices,count=geo.attributes.position.count; vertices+=count;
      items.push({m,mat,mi,start,count,deco:obj===deco});
      const idx=geo.index?.array||Array.from({length:count},(_,i)=>i);
      for(let i=0;i<idx.length;i+=3){
        const flip=m.matrixWorld.determinant()<0;
        indexList.push(start+idx[i],start+idx[i+(flip?2:1)],start+idx[i+(flip?1:2)]);
      }
    });
  }
  const indices=new Uint32Array(indexList),fixed=new ArrayBuffer(vertices*16),attributes=new DataView(fixed);
  const uv=new T.Vector2(),rest=new Float32Array(vertices*3),parts=[],surfaceCounts={};
  for(const {m,mat,mi,start,count} of items){
    const a=m.geometry.attributes;mat.map?.updateMatrix();
    const source=asset.parser.associations.get(mat)?.materials;
    const weights=partMap(m,source,start,count,anatomy,rest,base,size);
    for(const w of weights)parts.push(w);
    for(let i=0;i<count;i++){
      const at=(start+i)*16;
      if(a.uv){uv.fromBufferAttribute(a.uv,i);if(mat.map)uv.applyMatrix3(mat.map.matrix);}else uv.set(.5,.5);
      attributes.setFloat32(at,uv.x,true);attributes.setFloat32(at+4,mat.map?.flipY?1-uv.y:uv.y,true);
      fieldTint.copy(mat.color||new T.Color(1,1,1));
      if(mat.vertexColors&&a.color){fieldTint.r*=a.color.getX(i);fieldTint.g*=a.color.getY(i);fieldTint.b*=a.color.getZ(i);}
      fieldTint.convertLinearToSRGB();
      for(const [k,c] of [fieldTint.r,fieldTint.g,fieldTint.b,mat.opacity??1].entries())attributes.setUint8(at+8+k,Math.round(T.MathUtils.clamp(c,0,1)*255));
      const w=weights[i];
      if(mi>=256)throw Error('Too many field materials: '+id);
      attributes.setUint32(at+12,mi|skinResponse(w,anatomy)|(w.fx<<16)|(Math.round(255*w.weight)<<20)|
                           ((w.skull>=.52 && w.fx!==1 ? 1 : 0)<<28),true);
      if(w.fx)surfaceCounts[w.fx]=(surfaceCounts[w.fx]||0)+1;
    }
  }
  const gait=skeleton(root,id),secondary=secondaryRig(root,id);
  const native={idle,walk:find(/walk/i,/locomotion/i),run:find(/run/i),strike:find(/buturi/i,/fight_b/i,/attack01/i),
    beam:find(/tokusyu/i,/fight_d/i,/impactrueno/i),burst:find(/roar/i,/fight_d/i),hurt:find(/damage/i,/hitreact/i),greet:find(/glad/i,/happy/i)};
  const height=(await window.referenceHeight(id))||size.y,positions=new Float32Array(vertices*3),normals=new Float32Array(vertices*3);
  let rootJoint=null;root.traverse(b=>{if(!rootJoint&&b.isBone&&/^(hips|waist)(_|$)/i.test(b.name))rootJoint=b;});
  const bind=[];root.traverse(b=>{if(b.isBone)bind.push([b,b.position.clone(),b.quaternion.clone(),b.scale.clone()]);});
  const reset=()=>{mixer.stopAllAction();for(const [b,p,q,s] of bind){b.position.copy(p);b.quaternion.copy(q);b.scale.copy(s);}};
  const reports={},extents={idle:[0,0],all:[0,0]};
  let standingPika,soleHeight;
  for(const kind of clipNames){
    const clip=native[kind],loop=['idle','walk','run'].includes(kind),n=counts[kind];
    reset();if(clip)mixer.clipAction(clip).reset().play();
    const origin=new T.Vector3(),travel=new T.Vector3();
    if(clip&&rootJoint){
      mixer.setTime(0);root.updateMatrixWorld(true);rootJoint.getWorldPosition(origin);
      mixer.setTime(clip.duration*.99999);root.updateMatrixWorld(true);rootJoint.getWorldPosition(travel).sub(origin);
    }
    const data=new Int16Array(vertices*4*n);
    for(let frame=0;frame<n;frame++){
      const t=frame/(loop?n:n-1),p=movement(kind,t);
      if(clip)mixer.setTime(Math.min(.99999,t)*clip.duration);
      else {for(const [b,,q] of bind)b.quaternion.copy(q);gait(p);secondary(p);}
      root.updateMatrixWorld(true);
      for(const item of items){
        const {m,start,count}=item;m.skeleton?.update();
        for(let i=0;i<count;i++){
          m.getVertexPosition(i,fieldV).applyMatrix4(m.matrixWorld);
          if(!item.deco && !clip && (!m.isSkinnedMesh||gait.joints<5))loosePose(fieldV,base,size,p,id);
          if(!item.deco && clip && p.stride){fieldV.x-=travel.x*t;fieldV.z-=travel.z*t;}
          let j=(start+i)*3;
          const planted=kind==='idle' && anatomy.grounded;
          if(planted)plantedPose(fieldV,rest,j,parts[start+i],size,t,anatomy.tissue);
          positions[j]=(fieldV.x-center.x)/height;
          positions[j+1]=(fieldV.y-base.min.y)/height+(!clip && !planted ? p.lift*.54:0);
          positions[j+2]=(fieldV.z-center.z)/height;
          if(kind==='idle' && !anatomy.grounded && anatomy.tissue==='rigid'){
            const phase=t*Math.PI*2;
            const roll=.038*Math.sin(phase),x=positions[j],y=positions[j+1]-.43;
            positions[j]=x*Math.cos(roll)-y*Math.sin(roll);
            positions[j+1]=.43+x*Math.sin(roll)+y*Math.cos(roll)+.026*Math.sin(phase+.82);
          }
        }
      }
      // RGSS owns travel, lunge and floor height. Imported battle clips often
      // contain a second root leap (Thunder Shock almost a full body height).
      // Keep the joint performance while registering the feet at the map mark.
      if(clip && !(kind==='idle' && anatomy.grounded)){
        let low=Infinity,minX=Infinity,maxX=-Infinity,minZ=Infinity,maxZ=-Infinity;
        for(let j=0;j<positions.length;j+=3){low=Math.min(low,positions[j+1]);minX=Math.min(minX,positions[j]);maxX=Math.max(maxX,positions[j]);minZ=Math.min(minZ,positions[j+2]);maxZ=Math.max(maxZ,positions[j+2]);}
        const midX=(minX+maxX)*.5,midZ=(minZ+maxZ)*.5;
        const dx=midX-T.MathUtils.clamp(midX,-.15,.15),dz=midZ-T.MathUtils.clamp(midZ,-.22,.22);
        const dy=low-T.MathUtils.clamp(low,-.025,p.stride?.062:.10);
        for(let j=0;j<positions.length;j+=3){positions[j]-=dx;positions[j+1]-=dy;positions[j+2]-=dz;}
      }
      if(id==='pikachu'){
        chibiPikachu(positions,parts);
        if(kind==='idle'){
          if(!standingPika){
            standingPika=positions.slice();
            soleHeight=Math.max(...standingPika.filter((_,i)=>i%3===1));
          }else{
            // Register the soles after retargeting the face and ears. Fade
            // above the ankle so cheek breathing cannot pull a paw along.
            for(let j=0;j<positions.length;j+=3){
              const w=smooth(.115,.23,standingPika[j+1]/soleHeight);
              for(let k=0;k<3;k++)positions[j+k]=standingPika[j+k]+w*(positions[j+k]-standingPika[j+k]);
            }
          }
        }
      }
      if(id==='rayquaza')skySerpent(positions);
      if(kind==='idle' && frame===0 && anatomy.skullBox){
        const box=anatomy.skullBox;
        for(let i=0;i<vertices;i++){
          const j=i*3,k=i*16+12,tag=attributes.getUint32(k,true);
          if([0,1,2].every(a=>positions[j+a]>=box[a] && positions[j+a]<=box[a+3])){
            attributes.setUint32(k,tag|0x10000000,true);
          }
        }
      }
      if(kind==='idle' && frame===0 && anatomy.responseRegion){
        // Loose tail bulbs and swept-back horns on these rigs have no
        // dedicated weighted joint. Register the skin once in the neutral pose.
        for(let i=0;i<vertices;i++){
          let w=1;
          for(const [axis,a,b] of anatomy.responseRegion){
            const v=positions[i*3+axis];w*=a<b ? smooth(a,b,v) : 1-smooth(b,a,v);
          }
          const k=i*16+12,tag=attributes.getUint32(k,true);
          const weight=Math.max((tag>>>11)&31,Math.round(31*w));
          attributes.setUint32(k,(tag&~(31<<11))|(weight<<11),true);
        }
      }
      let radius=0,top=0;
      for(let j=0;j<positions.length;j+=3){radius=Math.max(radius,Math.hypot(positions[j],positions[j+2]));top=Math.max(top,positions[j+1]+.41*Math.abs(positions[j+2]));}
      for(const scope of kind==='idle'?['idle','all']:['all']){
        extents[scope][0]=Math.max(extents[scope][0],radius*2);extents[scope][1]=Math.max(extents[scope][1],top);
      }
      normals.fill(0);
      for(let k=0;k<indices.length;k+=3){
        const a=indices[k]*3,b=indices[k+1]*3,c=indices[k+2]*3;
        const x=positions[b]-positions[a],y=positions[b+1]-positions[a+1],z=positions[b+2]-positions[a+2];
        const u=positions[c]-positions[a],v=positions[c+1]-positions[a+1],w=positions[c+2]-positions[a+2];
        const nx=y*w-z*v,ny=z*u-x*w,nz=x*v-y*u;
        for(const j of [a,b,c]){normals[j]+=nx;normals[j+1]+=ny;normals[j+2]+=nz;}
      }
      for(let i=0;i<vertices;i++){
        const j=i*3,k=(frame*vertices+i)*4;
        for(let a=0;a<3;a++){
          const q=Math.round(positions[j+a]*2048);
          if(Math.abs(q)>32766||!Number.isFinite(q))throw Error(id+'/'+kind+' invalid mesh extent '+q);
          data[k+a]=q;
        }
        let x=normals[j],y=normals[j+1],z=normals[j+2],len=Math.abs(x)+Math.abs(y)+Math.abs(z)||1;
        x/=len;y/=len;if(z<0){const px=x;x=(1-Math.abs(y))*(x<0?-1:1);y=(1-Math.abs(px))*(y<0?-1:1);}
        data[k+3]=(Math.round(x*127)&255)|((Math.round(y*127)&255)<<8);
      }
    }
    await window.writePoses(kind,encode64(data));reports[kind]=clip?.name||(gait.joints>=5?'rig':'deform');
  }
  const atlas=textureSheet(materials);scene.remove(deco);
  const dispose=new Set();for(const {m,mat} of items){dispose.add(m.geometry);dispose.add(mat);if(mat.map)dispose.add(mat.map);}
  mixer.uncacheRoot(root);for(const obj of dispose)obj.dispose();
  return {vertices,indices:indices.length,materials:materials.length,fixed:encode64(new Uint8Array(fixed)),
    faces:encode64(indices),table:encode64(atlas.table),texture:atlas.png,actions:reports,extents,anatomy:{...anatomy,surfaceCounts}};
};
