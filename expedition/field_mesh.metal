#include <metal_stdlib>
using namespace metal;
struct Fixed { packed_float2 uv; uchar4 tint; uint material; };
struct Surface { float4 rect; uint wrapU,wrapV,flags; float cutoff; };
struct View {
    uint count, n, shadow;
    float yawC,yawS,tiltC,tiltS,bankC,bankS;
    float density,left,top,width,height,sunX,sunY;
    uint first[8]; float weight[8];
    uint trainer; float headC,headS,nodC,nodS,neck,eyesX,eyesY,blink,clock; uint emitters; float waterRing; float plume[72];
};
struct Varying {
    float4 position [[position]];
    float2 uv; float4 tint; float3 normal;
    uint material [[flat]]; float3 local; float flow; uint channel [[flat]];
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
    const uint tag=fixed[i].material, kind=(tag>>16)&15;
    const float flow=float((tag>>20)&255)/255.;
    const float3 local=p;
    if(kind==5){
        // Different heights and lobes rise at different rates. Root skinning,
        // shadow and turn all use these same three-dimensional coordinates.
        float a=dot(p,float3(13.,3.,7.)), b=dot(p,float3(-8.,2.,11.));
        float stir=sin(v.clock*7.1+a)+.46*sin(v.clock*13.3+b);
        p.x+=flow*(.027*stir); p.z+=flow*.024*cos(v.clock*8.7+b);
        p.y+=flow*(.036*sin(v.clock*9.4+a)+.022*cos(v.clock*5.7+b));
    }else if(kind==2 || kind==7){
        float wave=sin(v.clock*4.3+atan2(p.z,p.x)*3.+p.y*6.);
        p.x+=flow*.014*wave; p.y+=flow*.016*cos(v.clock*5.1+p.z*9.);
    }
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
    o.uv=fixed[i].uv;o.tint=float4(fixed[i].tint)/255;o.normal=rotate(n,v);o.material=tag&65535; o.local=local; o.flow=flow; o.channel=kind;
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
    if(v.channel==1)discard_fragment();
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
    if(m.flags&32)return cam.shadow ? float4(.15,.19,.24,1) : paint;
    if(cam.shadow)return float4(.15,.19,.24,1);
    const float3 normal=normalize(v.normal)*(front?1.0:-1.0);
    const float3 key=normalize(float3(cam.sunX>0?-.57:.57,.89,.48));
    const float lit=dot(normal,key),eye=float(m.flags&1);
    const float band=smoothstep(-.20,.19,lit);
    const float3 shade=mix(float3(.71,.75,.82),float3(1.025,1.016,1.0),band);
    const float edge=smoothstep(.02,.30,abs(dot(normal,float3(0,cam.tiltS,cam.tiltC))));
    float3 rgb=paint.rgb*mix(shade*(.91+.09*edge),float3(1),eye);
    float f=saturate(v.flow),clock=cam.clock;
    if(v.channel==2){
        float crest=pow(.5+.5*cos(dot(v.local,float3(21.,28.,-13.))-clock*7.),4.);
        rgb=mix(rgb,float3(.44,.89,1.),.23+.37*f)+crest*f*float3(.27,.34,.32);
    }else if(v.channel>=3){
        float phase=.5+.5*sin(clock*(v.channel==4?2.7:4.6)+dot(v.local,float3(5.,9.,-3.)));
        float3 light=v.channel==3?float3(.36,.26,.06):v.channel==6?float3(.46,.12,.045):
                     v.channel==5?float3(.09,.27,.23):float3(.25,.21,.24);
        rgb+=light*f*pow(phase,3.);
    }
    return float4(saturate(rgb),paint.a);
}

// Integrate emitting gas along the camera ray. Surface triangles on the
// original fire mesh only supply skinned source locations and never draw.
vertex float4 volumeQuad(uint i [[vertex_id]]) {
    return float4(i==1?3.:-1.,i==2?3.:-1.,0.,1.);
}
float randCell(float3 p){
    p=fract(p*.1031);p+=dot(p,p.yzx+33.33);return fract((p.x+p.y)*p.z);
}
float gasNoise(float3 p){
    float3 cell=floor(p),f=fract(p); f=f*f*(3.-2.*f);
    float a=mix(randCell(cell),randCell(cell+float3(1,0,0)),f.x);
    float b=mix(randCell(cell+float3(0,1,0)),randCell(cell+float3(1,1,0)),f.x);
    float c=mix(randCell(cell+float3(0,0,1)),randCell(cell+float3(1,0,1)),f.x);
    float d=mix(randCell(cell+float3(0,1,1)),randCell(cell+1.),f.x);
    return mix(mix(a,b,f.y),mix(c,d,f.y),f.z);
}
float3 unrotate(float3 q,constant View &v){
    float x=q.x*v.yawC-q.z*v.yawS,z=q.x*v.yawS+q.z*v.yawC;
    return float3(x*v.bankC+q.y*v.bankS,-x*v.bankS+q.y*v.bankC,z);
}
struct Media { float4 rgba [[color(0)]]; float depth [[depth(any)]]; };
fragment Media burningGas(float4 pixel [[position]],constant View &v [[buffer(2)]]) {
    float2 screen=(pixel.xy+float2(v.left,v.top))/v.density;
    float3 plane=unrotate(float3(screen.x,-screen.y*v.tiltC,screen.y*v.tiltS),v);
    float3 eye=unrotate(float3(0,v.tiltS,v.tiltC),v);
    float nearD=-100.,farD=100.;
    float3 lo=float3(1e3),hi=-lo;
    for(uint j=0;j<v.emitters;j++){
        uint k=j*8;float3 c=float3(v.plume[k],v.plume[k+1],v.plume[k+2]);
        float3 r=float3(v.plume[k+3],v.plume[k+4],v.plume[k+5]);
        lo=min(lo,c-r);hi=max(hi,c+r);
    }
    if(v.waterRing>0.){lo=min(lo,float3(-.85,.04,-.85));hi=max(hi,float3(.85,.9,.85));}
    float3 inv=1./select(eye,float3(.00001),abs(eye)<.00001);
    float3 d1=(lo-plane)*inv,d2=(hi-plane)*inv;
    float3 dn=max(d1,d2),df=min(d1,d2);
    nearD=min(dn.x,min(dn.y,dn.z));farD=max(df.x,max(df.y,df.z));
    if(nearD<=farD)discard_fragment();
    const int samples=27;float step=(nearD-farD)/samples;
    float trans=1.,front=farD;bool located=false;float3 rgb=0;
    for(int i=0;i<samples;i++){
        float layer=nearD-(i+.5)*step;
        float3 pos=plane+eye*layer;
        float energy=0.,temperature=0.;float3 tint=0;
        for(uint j=0;j<v.emitters;j++){
            uint k=j*8;float3 c=float3(v.plume[k],v.plume[k+1],v.plume[k+2]);
            float3 r=float3(v.plume[k+3],v.plume[k+4],v.plume[k+5]);
            float3 q=(pos-c)/r;if(any(abs(q)>1.))continue;
            float h=q.y*.5+.5,seed=float(j)*4.917;
            float3 adv=float3(q.x*1.7+seed,h*2.7-v.clock*1.65,q.z*1.7-seed*.64);
            float swirl=gasNoise(adv*.81+float3(7,0,5));
            float curl=gasNoise(adv*.86+float3(0,4,2));
            float2 core=q.xz+(float2(swirl,curl)-.5)*(.38+1.3*h);
            core.y+=h*h*.30;
            float lift=gasNoise(float3(q.x*2.9+seed,q.z*2.9,v.clock*1.9));
            float ceiling=.66+.29*lift+.09*sin(v.clock*3.1+seed);
            float envelope=(1.-smoothstep(.70,.985,abs(q.x)))*(1.-smoothstep(.70,.985,abs(q.z)));
            float rim=length(core);
            float n=gasNoise(adv+float3(curl*1.6,0,swirl*1.7))*.68+gasNoise(adv*2.37+float3(3,-v.clock*.65,7))*.32;
            // Buoyant packets roll, detach and disappear above the feed.
            float radius=mix(.65,.18,h)+.14*sin(9.*h-v.clock*5.2+seed);
            float field=radius-rim+(n-.49)*(.48+1.43*h)-h*h*.18;
            float fade=smoothstep(.018,.19,h)*(1.-smoothstep(ceiling-.22,ceiling,h))*envelope;
            float den=smoothstep(-.10,.31,field)*fade;
            float temp=saturate(.16+field*.81+.51*(1.-h)+(n-.5)*.71);
            energy+=den*(3.1/max(.065,r.y));temperature=max(temperature,temp);
        }
        tint=mix(float3(.88,.125,.025),float3(1.,.59,.085),smoothstep(.38,.74,temperature));
        tint=mix(tint,float3(1.,.96,.64),smoothstep(.70,1.,temperature));
        if(v.waterRing>0.){
            float theta=atan2(pos.z,pos.x),rad=length(pos.xz);
            for(int j=0;j<2;j++){
                float a=theta*(j==0?1.:-1.)+v.clock*1.5;
                float axis=.61+.065*j+.024*sin(a*3.-v.clock*2.);
                float level=.27+.23*j+.105*sin(theta+j*2.+v.clock*.68);
                float dist=length(float2(rad-axis,(pos.y-level)*1.25));
                float den=(1.-smoothstep(.011,.046,dist))*(.34+.66*smoothstep(-.7,.2,cos(a*2.+j)));
                if(den>0.){energy+=den*40.*v.waterRing;tint=mix(float3(.24,.68,.91),float3(.86,.98,1.),pow(.5+.5*cos(4.*a),4.));}
            }
        }
        float absorb=1.-exp(-energy*step);
        if(!located && trans*(1.-absorb)<.95){front=layer;located=true;}
        rgb+=trans*absorb*tint;trans*=1.-absorb;
        if(trans<.015)break;
    }
    float alpha=1.-trans;if(alpha<.017)discard_fragment();
    return {float4(rgb/alpha,alpha),.5-front/64.};
}
