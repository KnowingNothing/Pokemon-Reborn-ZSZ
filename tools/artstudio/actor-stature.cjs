// Bilinear inverse sampling in premultiplied colour. Straight RGBA is returned
// for PNG. Transparent neighbours never create dark or pale outlines.
function sample(src,w,h,x,y,out,k){
  const l=Math.floor(x),t=Math.floor(y);
  if(l<0||t<0||l>=w-1||t>=h-1)return 0;
  const u=x-l,v=y-t,j=(t*w+l)*4,row=w*4;
  const a=(1-u)*(1-v)*src[j+3],b=u*(1-v)*src[j+7],
        c=(1-u)*v*src[j+row+3],d=u*v*src[j+row+7],al=a+b+c+d;
  if(al<.5)return 0;
  // A translucent edge on a sleeve or hip covers the lower layer. Replacing
  // its alpha here would cut an outline-shaped hole through both layers.
  const under=out[k+3]*(1-al/255),combined=al+under;
  for(let n=0;n<3;n++)out[k+n]=Math.round((src[j+n]*a+src[j+4+n]*b+src[j+row+n]*c+src[j+row+4+n]*d+out[k+n]*under)/combined);
  return out[k+3]=Math.min(255,Math.round(combined));
}
module.exports={sample};
