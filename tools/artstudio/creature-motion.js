// Poses are sampled at build time. All three attacks share the game's contact frame.
import * as T from 'three';
export const clips = ['idle','walk','run','strike','beam','burst','hurt','greet','dodge'];
const angles=[new T.Vector3(1,0,0),new T.Vector3(0,1,0),new T.Vector3(0,0,1)];
const flying=new Set('articuno moltres zapdos lugia hooh yveltal pidgeot spearow crobat latias latios rayquaza butterfree beedrill'.split(' '));
const wave=(t,points)=>{const x=Math.min(t,1)*(points.length-1),i=Math.floor(x);return points[i]+((points[i+1]??points[i])-points[i])*(x-i);};
export function movement(kind,t) {
  const loop=2*Math.PI*t;
  const stride=kind==='walk'||kind==='run', fast=kind==='run';
  const attack=['strike','beam','burst'].includes(kind), greet=kind==='greet';
  const drive=attack?wave(t,kind==='burst'?[0,-.7,-1,1,.65,.20,0]:kind==='beam'?[0,-.46,-.72,.9,.67,.19,0]:[0,-.35,-.68,1,.55,-.10,0]):0;
  const pain=kind==='hurt'?wave(t,[0,1,.55,-.18,0]):0;
  const joy=greet?wave(t,[0,.22,1,.55,.95,.27,0]):0;
  const evade=kind==='dodge'?Math.sin(t*Math.PI):0;
  const accent=attack?Math.sin(Math.PI*t):0;
  return {stride,fast,jab:kind==='strike'?accent:0,aim:kind==='beam'?accent:0,
    flare:kind==='burst'?accent:0,cycle:loop,step:stride?Math.sin(loop)*(fast?1.24:.88):0,drive,pain,joy,evade,
    breath:Math.sin(loop), lift:(stride?Math.abs(Math.sin(loop))*(fast?.079:.032):0)+joy*.09+evade*.12+(kind==='burst'?Math.max(0,drive)*.11:0),
    curl:attack?Math.sin(t*Math.PI)*.55:greet?Math.sin(t*Math.PI*4)*.5:0};
}
export function skeleton(root,id) {
  const bones=[];
  root.updateMatrixWorld(true);
  root.traverse(b=>{
    if(!b.isBone)return;
    const name=b.name.toLowerCase().replace(/_\d+$/,'').replace(/[^a-z0-9]/g,'');
    const side=/^(?:left|l(?!ower))/.test(name)?1:/^(?:right|r(?!oot))/.test(name)?-1:0;
    const part=name.replace(/^(?:left|right|[lr](?=arm|thigh|leg|foot|hip|upper|hind|fore|shoulder|hand|wing|ear|front|shin|knee))/,'');
    let group;
    if(/thigh|upperleg|hindleg|^hip$/.test(part)&&side)group='hip';
    else if(/^(leg|shin|knee|calf|lowerleg)/.test(part)&&side)group='knee';
    else if(/^(foot|ankle|toe)/.test(part)&&side)group='foot';
    else if(/^(arm|upperarm|frontleg|shoulder)/.test(part)&&side)group='arm';
    else if(/forearm|lowerarm|elbow/.test(part)&&side)group='elbow';
    else if(/wing/.test(part)&&side)group='wing';
    else if(/ear/.test(part)&&side)group='ear';
    else if(/^neck/.test(part))group='neck';
    else if(/tail|feeler|tentacle|ribbon/.test(part))group='tail';
    else if(/^head(?:\d|$)/.test(part))group='head';
    else if(/^spine[12]?$|^chest$|^waist$/.test(part))group='body';
    if(!group)return;
    const inv=b.getWorldQuaternion(new T.Quaternion()).invert();
    bones.push({b,group,part,side,bind:b.quaternion.clone(),axes:angles.map(a=>a.clone().applyQuaternion(inv))});
  });
  const turn=new T.Quaternion();
  const apply=p=>{
    for(const j of bones){
      const {b,group,side:s}=j;let x=0,y=0,z=0;
      switch(group){
        case 'hip': x=.67*p.step*s-.22*p.drive+.32*p.evade+.24*p.jab*s;z=s*.21*(p.aim+p.flare);break;
        case 'knee': x=-.78*Math.max(0,-p.step*s)-.39*Math.max(0,-p.drive)-.57*p.evade;break;
        case 'foot': x=-.24*p.step*s;break;
        case 'arm': x=-.43*p.step*s-.28*p.drive-(s===1?.52:.28)*p.joy+.27*p.pain;z=s*(.24*p.drive+.38*p.joy+.68*p.flare);x-=p.jab*(s===1?.72:-.12)+.32*p.aim;break;
        case 'elbow':x=-.28*Math.max(0,p.step*s)-.41*p.joy-.40*Math.max(0,-p.drive);break;
        case 'wing':z=s*(Math.sin(p.cycle)*.32+(p.fast?.2:0)+p.drive*.42+p.joy*.29+p.flare*.57);break;
        case 'ear':x=.11*p.breath+.38*p.drive+.23*p.joy-.39*p.pain;z=s*(p.joy*.18+p.drive*.12);break;
        case 'tail':{const delay=(Number(j.part.match(/\d+/)?.[0])||1)*.32;
          y=.105*Math.sin(p.cycle-delay)+.15*p.curl; x=.12*p.drive+.11*p.joy;break;}
        case 'neck':x=.017*p.breath+.052*p.drive-.055*p.pain+(id==='arceus'?-.043:0); y=.018*Math.sin(p.cycle-.5);break;
        case 'head':x=.048*p.breath+.24*p.drive-.40*p.pain+.26*p.joy-.27*p.flare;y=p.joy*.22;z=.09*p.joy;break;
        case 'body':x=(p.fast?.13:0)+.16*p.drive-.19*p.pain+.14*p.evade;z=.025*p.step+.10*p.pain;break;
      }
      b.quaternion.copy(j.bind);
      for(const [index,value] of [x,y,z].entries()) if(value)b.quaternion.multiply(turn.setFromAxisAngle(j.axes[index],value));
    }
  };
  apply.joints=bones.length;
  return apply;
}
// Models without a usable armature have their mesh deformed in world space. The
// mask separates paws, haunches and the head; floating bodies undulate at their rim.
export function celMaterials(root,id,bounds,hasSkeleton) {
  const size=bounds.getSize(new T.Vector3()),origin=bounds.min;
  const pose={value:new T.Vector4()},extra={value:new T.Vector4()},articulation={value:new T.Vector3()};
  const grad=new T.DataTexture(new Uint8Array([92,92,92,255,105,105,105,255,238,238,238,255,255,255,255,255]),4,1);
  grad.magFilter=grad.minFilter=T.NearestFilter;grad.needsUpdate=true;
  const materials=new Map();
  function replace(m){
    if(materials.has(m))return materials.get(m);
    // The irises are painted animation cels. A diffuse terminator crossing
    // the eye erases its pupil at the field camera's viewing angle.
    if(m.map) m.map.anisotropy=8;
    if(/(?:eye|iris)/i.test(m.map?.name||'')){
      const eye=new T.MeshBasicMaterial({map:m.map,color:m.color,alphaMap:m.alphaMap,
        transparent:m.transparent,opacity:m.opacity,alphaTest:m.alphaTest,side:m.side,depthWrite:m.depthWrite});
      materials.set(m,eye); return eye;
    }
    const n=new T.MeshToonMaterial({color:m.color||0xffffff,map:m.map||null,alphaMap:m.alphaMap||null,gradientMap:grad,
      transparent:m.transparent,opacity:m.opacity,alphaTest:m.alphaTest,side:m.side,vertexColors:m.vertexColors,depthWrite:m.depthWrite,
      emissive:m.emissive||0,emissiveMap:m.emissiveMap||null});
    if(!hasSkeleton)n.onBeforeCompile=shader=>{
      Object.assign(shader.uniforms,{joints:pose,secondary:extra,cue:articulation,bodyMin:{value:origin},bodySize:{value:size}});
      shader.vertexShader='uniform vec4 joints, secondary;uniform vec3 bodyMin,bodySize,cue;\n'+shader.vertexShader;
      shader.vertexShader=shader.vertexShader.replace('#include <skinning_vertex>',`#include <skinning_vertex>
        vec3 npos=((modelMatrix*vec4(transformed,1.)).xyz-bodyMin)/max(bodySize,vec3(.0001));
        float side= smoothstep(.32,.68,npos.x)*2.-1.;
        float paw=1.-smoothstep(.16,.60,npos.y);
        float diagonal=side*(1.-2.*smoothstep(.33,.67,npos.z));
        float head=smoothstep(.40,.93,npos.y);
        float rim=pow(abs(side),2.5);
        vec3 d=vec3(joints.w*head*.070 + secondary.w*head*.044,
          max(0.,joints.x*diagonal)*paw*.135 + joints.y*head*.088 + secondary.x*head*.08 + secondary.y*rim*.073,
          joints.x*diagonal*paw*.27 + joints.y*head*.21 - secondary.z*head*.14 + secondary.x*head*.07);
        d.x+=side*rim*head*(.12*cue.z+.06*cue.y);
        d.y+=rim*head*.14*cue.z - head*.045*cue.y + joints.z*.07*(1.-head);
        d.z+=paw*side*.12*cue.x + head*head*.17*secondary.x;
        transformed += inverse(mat3(modelMatrix))*(d*bodySize.y);`);
    };
    materials.set(m,n);return n;
  }
  root.traverse(o=>{if(o.isMesh)o.material=Array.isArray(o.material)?o.material.map(replace):replace(o.material);});
  return p=>{articulation.value.set(p.jab,p.aim,p.flare);pose.value.set(p.step,p.drive,p.evade,p.pain);
    extra.value.set(p.joy,Math.sin(p.cycle)*(flying.has(id)?1:.32),p.pain,p.breath);};
}
export function ink(canvas,pixels=1.4) {
  const stencil=document.createElement('canvas'),out=document.createElement('canvas');
  for(const c of [stencil,out]){c.width=canvas.width;c.height=canvas.height;}
  const s=stencil.getContext('2d');s.drawImage(canvas,0,0);s.globalCompositeOperation='source-in';s.fillStyle='#293343';s.fillRect(0,0,stencil.width,stencil.height);
  const ctx=out.getContext('2d');
  for(const [dx,dy] of [[-1,0],[1,0],[0,-1],[0,1]])ctx.drawImage(stencil,dx*pixels,dy*pixels);
  ctx.drawImage(canvas,0,0);return out;
}
