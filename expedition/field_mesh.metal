#include <metal_stdlib>
using namespace metal;
struct Fixed { packed_float2 uv; uchar4 tint; uint material; };
struct Surface { float4 rect; uint wrapU,wrapV,flags; float cutoff; };
struct View {
    uint count, n, shadow;
    float yawC,yawS,tiltC,tiltS,bankC,bankS;
    float density,left,top,width,height,sunX,sunY;
    uint first[8]; float weight[8];
    uint trainer; float headC,headS,nodC,nodS,neck,eyesX,eyesY,blink;
};
struct Varying {
    float4 position [[position]];
    float2 uv; float4 tint; float3 normal;
    uint material [[flat]];
};
float3 octNormal(short bits) {
    const float2 p=float2(as_type<char>(uchar(bits)),as_type<char>(uchar(ushort(bits)>>8)))/127.0;
    float3 n=float3(p,1-abs(p.x)-abs(p.y));
    if(n.z<0)n.xy=(1-abs(n.yx))*select(float2(-1),float2(1),n.xy>=0);
    return normalize(n);
}
float3 rotate(float3 p,constant View &v){
    const float x=v.bankC*p.x-v.bankS*p.y, y=v.bankS*p.x+v.bankC*p.y;
    return float3(x*v.yawC+p.z*v.yawS,y,-x*v.yawS+p.z*v.yawC);
}
float3 headTurn(float3 p,constant View &v){
    float y=p.y*v.nodC-p.z*v.nodS,z=p.y*v.nodS+p.z*v.nodC;
    return float3(p.x*v.headC+z*v.headS,y,-p.x*v.headS+z*v.headC);
}
vertex Varying poseVertex(uint i [[vertex_id]],device const Fixed *fixed [[buffer(0)]],
                          device const short4 *poses [[buffer(1)]],constant View &v [[buffer(2)]]) {
    float3 p=0,n=0;
    for(uint j=0;j<v.n;j++){
        const short4 k=poses[v.first[j]*v.count+i];p+=float3(k.xyz)*v.weight[j];n+=octNormal(k.w)*v.weight[j];
    }
    p/=2048;
    if(v.trainer){
        float w=float(fixed[i].tint.a)/255;float3 neck=float3(0,v.neck,0);
        p=mix(p,headTurn(p-neck,v)+neck,w);n=mix(n,headTurn(n,v),w);
    }
    p=rotate(p,v);
    const float2 screen=v.shadow ? float2(p.x+v.sunX*p.y,p.z*v.tiltS+v.sunY*p.y)
                                : float2(p.x,p.z*v.tiltS-p.y*v.tiltC);
    const float2 px=(screen*v.density-float2(v.left,v.top))/float2(v.width,v.height);
    Varying o;
    o.position=float4(2*px.x-1,1-2*px.y,.5-(p.y*v.tiltS+p.z*v.tiltC)/64,1);
    o.uv=fixed[i].uv;o.tint=float4(fixed[i].tint)/255;o.normal=rotate(n,v);o.material=fixed[i].material;
    return o;
}
float wrapUV(float x,uint mode) {
    if(mode==1)return saturate(x);
    if(mode==2)return 1-abs(2*fract(x*.5)-1);
    return fract(x);
}
float2 eyeUV(float2 uv,float4 eye,float sign,constant View &v){
    if(eye.z<.001)return uv;
    const float2 f=(uv-eye.xy)/eye.zw;
    const float w=1-smoothstep(.56,1.0,length(f));
    uv.x-=v.eyesX*sign*eye.z*.24*w;
    uv.y-=v.eyesY*eye.w*.17*w;
    // Close a lid over the iris while the surrounding face stays registered.
    uv.y+=eye.w*w*(f.y>.15 ? 1.04 : -.99)*v.blink;
    return uv;
}
float4 costume(Varying v,constant View &cam,device const Surface *mats,texture2d<float> atlas) {
    constexpr sampler s(coord::normalized,address::clamp_to_edge,filter::linear);
    if(mats[v.material].flags&8){
        // The hidden length of a ponytail has no painted face to project.
        // Shade the curved strand itself, with highlights along its length.
        float3 n=normalize(v.normal);
        float light=dot(n,normalize(float3(cam.sunX>0?-.48:.48,.69,.64)));
        float rib=.5+.5*cos((v.tint.b+.15*v.uv.y)*17.);
        float3 base=mats[v.material].rect.rgb;
        float3 coat=base*(.72+.32*smoothstep(-.42,.31,light));
        coat+=float3(.13,.115,.095)*smoothstep(.38,.85,light)*(.38+.62*rib);
        return float4(saturate(coat),1);
    }
    float facing=mix(cam.yawC,cam.yawC*cam.headC-cam.yawS*cam.headS,v.tint.a);
    float lateral=mix(cam.yawS,cam.yawS*cam.headC+cam.yawC*cam.headS,v.tint.a);
    float2 frontUV=v.uv, sideUV=float2(v.tint.r,v.uv.y);
    float2 backUV=float2(v.tint.g,v.uv.y);
    float t=abs(lateral),direction=lateral>=0?1.0:-1.0;
    // Oblique anime views keep the linework around an eye in register. Move
    // the near-eye landmarks of the two projections to the same screen point
    // before transferring the face to its profile drawing.
    float sideMix=smoothstep(.70,.90,t);
    const float4 eye=direction>0?mats[1].rect:mats[2].rect;
    const float4 profile=mats[3].rect;
    float faceArea=(1-smoothstep(.07,.18,abs(v.uv.y-eye.y)))*v.tint.a;
    if(facing>0 && eye.z>.001 && profile.z>.001 && faceArea>0){
        // Relative screen distances from the same near iris, projected
        // through the neutral volume. Use a single position for both images.
        float df=frontUV.x-eye.x;
        float ds=(sideUV.x-profile.x)*direction;
        float shared=df*abs(facing)-ds*t;
        float offsetY=mix(eye.y,profile.y,sideMix);
        frontUV.x=mix(frontUV.x,eye.x+shared,faceArea);
        sideUV.x=mix(sideUV.x,profile.x-shared*direction,faceArea);
        frontUV.y+=(eye.y-offsetY)*faceArea;
        sideUV.y+=(profile.y-offsetY)*faceArea;
    }
    if(facing<0){
        float ds=(sideUV.x-.51)*direction;
        float shared=(backUV.x-.5)*abs(facing)-ds*t;
        backUV.x=mix(backUV.x,.5+shared,t*.64);
        sideUV.x=mix(sideUV.x,.51-direction*shared,(1-sideMix)*.64);
    }
    frontUV=eyeUV(eyeUV(frontUV,mats[1].rect,1,cam),mats[2].rect,1,cam);
    sideUV=eyeUV(sideUV,profile,lateral>0?-1:1,cam);
    float3 front=atlas.sample(s,float2(frontUV.x/3,frontUV.y)).rgb;
    float3 side=atlas.sample(s,float2((1+sideUV.x)/3,sideUV.y)).rgb;
    float3 back=atlas.sample(s,float2((2+backUV.x)/3,backUV.y)).rgb;
    float local=v.tint.b*2-1;
    // The far hemisphere is dressed with the side material, so an eye or a
    // jacket emblem cannot reappear around the back of a turning figure.
    float hemi=smoothstep(-.39,-.18,local*(facing>=0?1:-1));
    float weight=(1-sideMix)*mix(hemi,1.,smoothstep(.83,.998,abs(facing)));
    float3 col=mix(side,facing>=0?front:back,weight);
    float key=dot(normalize(v.normal),normalize(float3(cam.sunX>0?-.5:.5,1,.6)));
    return float4(col*mix(float3(.88,.90,.95),float3(1.025,1.017,1.0),smoothstep(-.45,.5,key)),1);
}
fragment float4 surfaceColor(Varying v [[stage_in]],bool front [[front_facing]],constant View &cam [[buffer(2)]],
                            device const Surface *mats [[buffer(3)]],texture2d<float> atlas [[texture(0)]]) {
    const Surface m=mats[v.material];
    if(!cam.shadow && !front && !(m.flags&2))discard_fragment();
    if(cam.trainer){
        if(cam.shadow)return float4(.15,.19,.24,1);
        return costume(v,cam,mats,atlas);
    }
    const float2 size=float2(atlas.get_width(),atlas.get_height());
    const float2 uv=float2(wrapUV(v.uv.x,m.wrapU),wrapUV(v.uv.y,m.wrapV));
    constexpr sampler linearFilter(coord::normalized,address::clamp_to_edge,filter::linear);
    const float4 paint=atlas.sample(linearFilter,m.rect.xy+(.5+(size*m.rect.zw-1)*uv)/size)*v.tint;
    if(paint.a<m.cutoff)discard_fragment();
    if(cam.shadow)return float4(.15,.19,.24,1);
    const float3 normal=normalize(v.normal)*(front?1.0:-1.0);
    const float3 key=normalize(float3(cam.sunX>0?-.57:.57,.89,.48));
    const float lit=dot(normal,key),eye=float(m.flags&1);
    const float band=smoothstep(-.20,.19,lit);
    const float3 shade=mix(float3(.71,.75,.82),float3(1.025,1.016,1.0),band);
    const float edge=smoothstep(.02,.30,abs(dot(normal,float3(0,cam.tiltS,cam.tiltC))));
    return float4(saturate(paint.rgb * mix(shade*(.91+.09*edge),float3(1),eye)),paint.a);
}
