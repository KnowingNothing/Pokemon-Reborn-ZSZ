// The crown and the sole stay registered while the head grows and the torso
// shortens. The proportions belong to this adaptation of the expedition cast.
const young=new Set(['kid','molly','max','sam','koko','young_ash']);
const teens=new Set(['ash','ash_dp','ash_xy','misty','dawn','serena','may','alt','red']);
function profile(id,drawn){
  if(young.has(id))return drawn?[.194,.233]:[.213,.242];
  if(teens.has(id))return drawn?[.154,.194]:[.178,.207];
  // The animated turnarounds for Lin Du have a particularly narrow jaw.
  if(['girl','girl2','nb','nb2','boy','boy2'].includes(id))return [.145,.195];
  return drawn?[.151,.192]:[.160,.186];
}
const smooth=x=>{const t=Math.max(0,Math.min(1,x));return t*t*(3-2*t);};
// Bilinear inverse sampling in premultiplied colour. Straight RGBA is returned
// for PNG. Transparent neighbours never create dark or pale outlines.
function sample(src,w,h,x,y,out,k){
  const l=Math.floor(x),t=Math.floor(y);
  if(l<0||t<0||l>=w-1||t>=h-1)return 0;
  const u=x-l,v=y-t,j=(t*w+l)*4,row=w*4;
  const a=(1-u)*(1-v)*src[j+3],b=u*(1-v)*src[j+7],
        c=(1-u)*v*src[j+row+3],d=u*v*src[j+row+7],al=a+b+c+d;
  if(al<.5)return 0;
  for(let n=0;n<3;n++)out[k+n]=Math.round((src[j+n]*a+src[j+4+n]*b+src[j+row+n]*c+src[j+row+4+n]*d)/al);
  return out[k+3]=Math.round(al);
}
function landmark(src,w,box,head){
  const [left,top,width,height]=box,limit=Math.min(height,Math.ceil(head*.95));
  // The largest connected patch above the jaw separates the crown from a
  // raised throwing hand. Hats and hair move with the face.
  const used=new Uint8Array(width*limit),queue=new Int32Array(used.length);
  let best=0,headX=left+width/2,headTop=top;
  for(let start=0;start<used.length;start++){
    if(used[start]||src[4*((top+Math.floor(start/width))*w+left+start%width)+3]<64)continue;
    let n=1,at=0,mass=0,sum=0,first=limit;used[start]=1;queue[0]=start;
    while(at<n){
      const v=queue[at++],x=v%width,y=Math.floor(v/width),weight=1-.55*y/limit;
      mass+=weight;sum+=weight*x;first=Math.min(first,y);
      for(const z of [x?v-1:-1,x+1<width?v+1:-1,v-width,v+width]){
        if(z<0||z>=used.length||used[z])continue;
        if(src[4*((top+Math.floor(z/width))*w+left+z%width)+3]<64)continue;
        used[z]=1;queue[n++]=z;
      }
    }
    if(mass>best){best=mass;headX=left+sum/mass;headTop=top+first;}
  }
  return [headX,headTop];
}
function stylize(src,w,h,box,unit,proportions){
  const [l,t,bw,bh]=box,bottom=t+bh,oldHead=unit*proportions[0],newHead=unit*proportions[1];
  const [cx,crown]=landmark(src,w,box,oldHead);
  const out=Buffer.alloc(src.length),gain=newHead/oldHead;
  for(let y=t;y<bottom;y++)for(let x=Math.max(1,l-Math.ceil(oldHead*.4));x<Math.min(w-1,l+bw+Math.ceil(oldHead*.4));x++){
    const fromCrown=y-crown;
    const influence=1-smooth((Math.abs(x-cx)/oldHead-.66)/.7);
    let sy=y;
    if(fromCrown>=0){
      const mapped=fromCrown<=newHead ? crown+fromCrown/gain :
        crown+oldHead+(fromCrown-newHead)*(bottom-crown-oldHead)/Math.max(1,bottom-crown-newHead);
      sy+=(mapped-y)*influence;
    }
    const aboveShoulder=1-smooth((fromCrown-newHead*.76)/(newHead*.95));
    const sx=cx+(x-cx)/(1+(gain-1)*aboveShoulder*influence);
    sample(src,w,h,sx,sy,out,4*(y*w+x));
  }
  return out;
}
module.exports={stylize,profile,sample};
