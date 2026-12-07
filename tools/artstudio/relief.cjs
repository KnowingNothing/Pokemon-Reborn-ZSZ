// A shallow convex relief built from each cel's opaque silhouette. It leaves
// the ink and alpha intact; inner edges receive sky light and the far side cools.
function lightCel(src,w,h,human) {
  const z=new Float32Array(w*h),tint=human?1:.58;
  for(let y=1;y<h-1;y++)for(let x=1;x<w-1;x++){
    const i=y*w+x;
    if(src[i*4+3]<30)continue;
    z[i]=Math.min(z[i-1]+1,z[i-w]+1,z[i-w-1]+1.415,z[i-w+1]+1.415,32);
  }
  for(let y=h-2;y>0;y--)for(let x=w-2;x>0;x--){
    const i=y*w+x;
    if(z[i])z[i]=Math.min(z[i],z[i+1]+1,z[i+w]+1,z[i+w+1]+1.415,z[i+w-1]+1.415);
  }
  const raw=Buffer.from(src);
  for(let y=2;y<h-2;y++)for(let x=2;x<w-2;x++){
    const i=y*w+x,j=i*4,d=z[i];
    if(d<=.9)continue;
    // For drawn actors only, reveal a little of the crown and shoulders in the
    // oblique view. Inverse sampling preserves the outline and planted soles.
    const off=human?Math.min(3,Math.floor(.16*d)):0;
    const k=src[j+off*w*4+3]>170?j+off*w*4:j;
    const lum=(src[k]*.24+src[k+1]*.61+src[k+2]*.15)/255;
    const edge=(z[i+2]-z[i-2])*.20+(z[i+w*2]-z[i-w*2])*.135;
    const roll=Math.exp(-d/11.5), strength=Math.min(1,lum*4.2);
    const light=tint*strength*(edge*roll*.31-.026+.035*Math.min(1,d/15));
    const sky=Math.max(0,light)*20,shade=Math.max(0,-light)*22;
    raw[j]=Math.min(255,Math.max(0,src[k]*(1+light)+sky));
    raw[j+1]=Math.min(255,Math.max(0,src[k+1]*(1+light)+sky*.48));
    raw[j+2]=Math.min(255,Math.max(0,src[k+2]*(1+light)+shade));
  }
  return raw;
}
module.exports={lightCel};
