/* Camera-independent indexed geometry and sampled 3D poses share an MTLBuffer.
 * The two viewports draw the live body and its floor projection into a single
 * RGSS Bitmap. Reading back that small tile keeps the existing map depth order,
 * hit flashes, alpha picking and reflections on the normal game path. */
#import <Foundation/Foundation.h>
#import <Metal/Metal.h>
#import <MetalKit/MetalKit.h>
#import <zlib.h>
#include <math.h>
#include <stdint.h>
#import <simd/simd.h>

typedef uintptr_t VALUE;
extern VALUE rb_define_module(const char *),rb_ary_entry(VALUE,long),rb_ary_new_from_values(long,const VALUE *);
extern VALUE rb_str_new(const char *,long),rb_int2inum(long),rb_float_new(double);
extern char *rb_string_value_cstr(VALUE *);
extern int rb_num2int(VALUE);
extern double rb_num2dbl(VALUE);
extern void rb_define_singleton_method(VALUE,const char *,VALUE (*)(),int);
extern void rb_raise(VALUE,const char *,...);
extern VALUE rb_eRuntimeError,rb_eArgError;

typedef struct {
    uint32_t count,n,shadow;
    float yawC,yawS,tiltC,tiltS,bankC,bankS,density,left,top,width,height,sunX,sunY;
    uint32_t first[8]; float weight[8];
    uint32_t trainer; float headC,headS,nodC,nodS,neck,eyesX,eyesY,blink,clock; uint32_t emitters; float waterRing,joy,alarm,effort,pace,wet,dim,seed,vitality; uint32_t fireStyle; float plume[72];
} View;
typedef struct {int16_t x,y,z,normal;} Pose;
typedef struct {uint32_t vertex[3]; float bary[3],axis[3],radius,length;} SkinPort;
typedef struct {float l,t,r,b;} Bounds;
typedef struct {int left,top,width,height;} Crop;

@interface FieldModel : NSObject
@property (strong) id<MTLBuffer> data;
@property (strong) id<MTLTexture> texture;
@property (strong) NSData *sockets;
@property uint32_t vertices,indices,frames;
@property NSUInteger faces,materials,poses;
@end
@implementation FieldModel
@end
@interface FieldTarget : NSObject
@property (strong) id<MTLTexture> color,depth,resolved;
@property (strong) id<MTLBuffer> pixels;
@end
@implementation FieldTarget
@end
static id<MTLDevice> device;
static id<MTLCommandQueue> queue;
static id<MTLRenderPipelineState> pipeline,mediaPipeline;
static id<MTLDepthStencilState> depth,mediaDepth;
static NSCache<NSString *,FieldModel *> *models;
static NSCache<NSNumber *,FieldTarget *> *targets;
static NSUInteger samples;
static NSString *failure(NSString *text){return text ?: @"Unknown Metal error";}
static void check(BOOL ok,NSString *error) {
    if(!ok)rb_raise(rb_eRuntimeError,"Field mesh: %s",failure(error).UTF8String);
}
static VALUE start(VALUE self,VALUE source) {
    @autoreleasepool {
        if(pipeline)return rb_int2inum(1);
        device=MTLCreateSystemDefaultDevice();check(device!=nil,@"No Metal device");
        queue=[device newCommandQueue];NSError *error=nil;
        NSString *shader=[NSString stringWithUTF8String:rb_string_value_cstr(&source)];
        id<MTLLibrary> lib=[device newLibraryWithSource:shader options:nil error:&error];check(lib!=nil,error.localizedDescription);
        MTLRenderPipelineDescriptor *d=[MTLRenderPipelineDescriptor new];
        samples=[device supportsTextureSampleCount:4]?4:1;d.rasterSampleCount=samples;
        d.vertexFunction=[lib newFunctionWithName:@"poseVertex"];d.fragmentFunction=[lib newFunctionWithName:@"surfaceColor"];
        d.colorAttachments[0].pixelFormat=MTLPixelFormatRGBA8Unorm;d.depthAttachmentPixelFormat=MTLPixelFormatDepth32Float;
        pipeline=[device newRenderPipelineStateWithDescriptor:d error:&error];check(pipeline!=nil,error.localizedDescription);
        d.vertexFunction=[lib newFunctionWithName:@"volumeQuad"]; d.fragmentFunction=[lib newFunctionWithName:@"burningGas"];
        MTLRenderPipelineColorAttachmentDescriptor *color=d.colorAttachments[0];color.blendingEnabled=YES;
        color.sourceRGBBlendFactor=MTLBlendFactorSourceAlpha;color.destinationRGBBlendFactor=MTLBlendFactorOneMinusSourceAlpha;
        color.sourceAlphaBlendFactor=MTLBlendFactorOne;color.destinationAlphaBlendFactor=MTLBlendFactorOneMinusSourceAlpha;
        mediaPipeline=[device newRenderPipelineStateWithDescriptor:d error:&error];check(mediaPipeline!=nil,error.localizedDescription);
        MTLDepthStencilDescriptor *ds=[MTLDepthStencilDescriptor new];ds.depthWriteEnabled=YES;ds.depthCompareFunction=MTLCompareFunctionLessEqual;
        depth=[device newDepthStencilStateWithDescriptor:ds];
        ds.depthWriteEnabled=NO;mediaDepth=[device newDepthStencilStateWithDescriptor:ds];
        models=[NSCache new];models.totalCostLimit=192*1024*1024;
        targets=[NSCache new];targets.totalCostLimit=96*1024*1024;
        return rb_int2inum(1);
    }
}
static FieldModel *model(NSString *base) {
    FieldModel *m=[models objectForKey:base];if(m)return m;
    NSData *zip=[NSData dataWithContentsOfFile:[base stringByAppendingString:@".mesh"] options:NSDataReadingMappedIfSafe error:nil];
    check(zip.length>=8,base);
    uint32_t raw;memcpy(&raw,zip.bytes,4);
    check(raw>=20 && raw<=192*1024*1024,@"Invalid geometry length");
    m=[FieldModel new];m.data=[device newBufferWithLength:raw+1024 options:MTLResourceStorageModeShared];check(m.data!=nil,@"Geometry allocation failed");
    uLongf size=raw;
    int result=uncompress(m.data.contents,&size,(const Bytef *)zip.bytes+4,zip.length-4);
    check(result==Z_OK && size==raw,@"Invalid compressed geometry");
    uint32_t *h=m.data.contents;
    check(h[0]==0x314d5246 && h[1]>0 && h[1]<=160000 && h[2]>=3 && h[2]%3==0 && h[3]<=1000 && h[4]>0,@"Invalid geometry header");
    m.vertices=h[1];m.indices=h[2];m.frames=h[3];
    NSUInteger attrs=(NSUInteger)h[1]*16,faces=(NSUInteger)h[2]*4,surfaces=(NSUInteger)h[4]*32;
    NSUInteger poses=(NSUInteger)h[3]*h[1]*8;
    check(20+attrs+faces+surfaces+poses==raw,@"Geometry tables do not fit");
    m.faces=(256+attrs+255)&~255UL;m.materials=(m.faces+faces+255)&~255UL;m.poses=(m.materials+surfaces+255)&~255UL;
    char *bytes=m.data.contents;
    memmove(bytes+m.poses,bytes+20+attrs+faces+surfaces,poses);
    memmove(bytes+m.materials,bytes+20+attrs+faces,surfaces);
    memmove(bytes+m.faces,bytes+20+attrs,faces);
    memmove(bytes+256,bytes+20,attrs);
    MTKTextureLoader *loader=[[MTKTextureLoader alloc] initWithDevice:device];NSError *error=nil;
    m.texture=[loader newTextureWithContentsOfURL:[NSURL fileURLWithPath:[base stringByAppendingString:@".png"]]
                     options:@{MTKTextureLoaderOptionSRGB:@NO,MTKTextureLoaderOptionTextureUsage:@(MTLTextureUsageShaderRead)} error:&error];
    check(m.texture!=nil,error.localizedDescription);
    NSString *ports=[base stringByAppendingString:@".ports"];
    if([[NSFileManager defaultManager] fileExistsAtPath:ports]){
        m.sockets=[NSData dataWithContentsOfFile:ports];
        check(m.sockets.length>=12,@"Truncated skin ports");
        const uint32_t *h=m.sockets.bytes;
        check(h[0]==0x31545250 && h[1]>0 && h[1]<=9 && h[2]<4 && m.sockets.length==12+h[1]*sizeof(SkinPort),@"Invalid skin ports");
        const SkinPort *ports=(const SkinPort *)(h+3);
        for(unsigned i=0;i<h[1];i++)for(int j=0;j<3;j++)check(ports[i].vertex[j]<m.vertices,@"Skin port outside mesh");
    }
    [models setObject:m forKey:base cost:raw+m.texture.width*m.texture.height*4];
    return m;
}
static id<MTLTexture> targetTexture(MTLPixelFormat format,int w,int h,NSUInteger count) {
    MTLTextureDescriptor *d=[MTLTextureDescriptor texture2DDescriptorWithPixelFormat:format width:w height:h mipmapped:NO];
    if(count>1){d.textureType=MTLTextureType2DMultisample;d.sampleCount=count;}
    d.storageMode=MTLStorageModePrivate;d.usage=MTLTextureUsageRenderTarget;
    return [device newTextureWithDescriptor:d];
}
static FieldTarget *target(int w,int h) {
    NSNumber *key=@((uint32_t)w<<16|h);FieldTarget *t=[targets objectForKey:key];if(t)return t;
    t=[FieldTarget new];t.color=targetTexture(MTLPixelFormatRGBA8Unorm,w,h,samples);t.depth=targetTexture(MTLPixelFormatDepth32Float,w,h,samples);
    t.resolved=samples>1?targetTexture(MTLPixelFormatRGBA8Unorm,w,h,1):t.color;
    t.pixels=[device newBufferWithLength:(NSUInteger)w*h*4 options:MTLResourceStorageModeShared];
    check(t.color && t.depth && t.resolved && t.pixels,@"Frame allocation failed");
    [targets setObject:t forKey:key cost:(NSUInteger)w*h*(samples*8+8)];return t;
}
static void include(Bounds *b,float x,float y){
    b->l=fminf(b->l,x);b->r=fmaxf(b->r,x);b->t=fminf(b->t,y);b->b=fmaxf(b->b,y);
}
static Crop crop(Bounds b,float density) {
    int l=floorf(b.l*density)-2,t=floorf(b.t*density)-2;
    return (Crop){l,t,(int)ceilf(b.r*density)+2-l,(int)ceilf(b.b*density)+2-t};
}
static void viewport(id<MTLRenderCommandEncoder> e,FieldModel *m,View v,Crop c,int y) {
    v.left=c.left;v.top=c.top;v.width=c.width;v.height=c.height;
    [e setViewport:(MTLViewport){0,y,c.width,c.height,0,1}];
    [e setScissorRect:(MTLScissorRect){0,(NSUInteger)y,(NSUInteger)c.width,(NSUInteger)c.height}];
    [e setVertexBytes:&v length:sizeof(v) atIndex:2];[e setFragmentBytes:&v length:sizeof(v) atIndex:2];
    [e setRenderPipelineState:pipeline];[e setDepthStencilState:depth];
    [e drawIndexedPrimitives:MTLPrimitiveTypeTriangle indexCount:m.indices indexType:MTLIndexTypeUInt32 indexBuffer:m.data indexBufferOffset:m.faces];
    if(!v.shadow && (v.emitters || v.waterRing>0)){
        [e setRenderPipelineState:mediaPipeline];[e setDepthStencilState:mediaDepth];
        [e drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:3];
    }
}
static simd_float3 posedPoint(unsigned i,const Pose **keys,const View *v){
    simd_float3 q=0;
    for(unsigned k=0;k<v->n;k++){
        Pose p=keys[k][i];q+=(simd_float3){p.x,p.y,p.z}*(v->weight[k]/2048.f);
    }
    return q;
}
static void projectPoint(Bounds *b,simd_float3 p,const View *v,float margin){
    float x=p.x*v->bankC-p.y*v->bankS,y=p.x*v->bankS+p.y*v->bankC;
    float px=x*v->yawC+p.z*v->yawS,py=(-x*v->yawS+p.z*v->yawC)*v->tiltS-y*v->tiltC;
    include(b,px-margin,py-margin);include(b,px+margin,py+margin);
}
static void bindPlumes(FieldModel *m,const Pose **keys,View *v,Bounds *body){
    if(!m.sockets)return;
    const uint32_t *header=m.sockets.bytes;
    const SkinPort *ports=(const SkinPort *)(header+3);
    v->fireStyle=1+header[2];
    float joy=v->joy*(.49f+.12f*sinf(v->clock*13.f));
    float activated=fmaxf(v->effort,fmaxf(v->alarm*.93f,joy));
    float base=(float[]){0.f,.57f,.71f,.85f}[header[2]];
    if(header[2]==1)base*=.43f+.57f*v->vitality;
    float power=base+(1-base)*activated;
    if(power<.012f)return;
    for(unsigned i=0;i<header[1];i++){
        const SkinPort s=ports[i];
        simd_float3 a=posedPoint(s.vertex[0],keys,v),b=posedPoint(s.vertex[1],keys,v),c=posedPoint(s.vertex[2],keys,v);
        simd_float3 n=simd_cross(b-a,c-a);
        if(simd_length_squared(n)<1e-14f || simd_length_squared(b-a)<1e-12f)continue;
        simd_float3 u=simd_normalize(b-a);n=simd_normalize(n);
        simd_float3 axis=simd_normalize(u*s.axis[0]+simd_cross(n,u)*s.axis[1]+n*s.axis[2]);
        simd_float3 root=a*s.bary[0]+b*s.bary[1]+c*s.bary[2];
        float radius=s.radius*(.23f+.77f*sqrtf(power));
        float length=s.length*(.17f+.83f*power)*(1+.055f*sinf(v->clock*12.6f+i*3.1f));
        float *out=v->plume+8*v->emitters++;
        out[0]=root.x;out[1]=root.y;out[2]=root.z;out[3]=radius;
        out[4]=axis.x;out[5]=axis.y;out[6]=axis.z;out[7]=length;
        float pad=radius*1.65f+length*(.26f+.18f*v->pace);
        projectPoint(body,root,v,pad);projectPoint(body,root+axis*length,v,pad);
    }
}
static float option(VALUE args,int index){
    VALUE opt=rb_ary_entry(args,index);
    return opt==(VALUE)8 ? 0.f : rb_num2dbl(opt);
}
static VALUE draw(VALUE self,VALUE name,VALUE pairs,VALUE args) {
    @autoreleasepool {
        check(pipeline!=nil,@"Renderer is not ready");
        FieldModel *m=model([NSString stringWithUTF8String:rb_string_value_cstr(&name)]);
        View v={0};v.count=m.vertices;
        int n=rb_num2int(rb_ary_entry(pairs,0));check(n>=1 && n<=8,@"Invalid pose count");
        const Pose *poses=(const Pose *)((const char *)m.data.contents+m.poses),*keys[8];
        float sum=0;
        for(int k=0;k<n;k++){
            int f=rb_num2int(rb_ary_entry(pairs,1+k*2));float w=rb_num2dbl(rb_ary_entry(pairs,2+k*2));
            check(f>=0 && f<m.frames && w>=0 && isfinite(w),@"Invalid pose sample");
            if(w<=.00001)continue;
            int j=v.n++;v.weight[j]=w;v.first[j]=f;keys[j]=poses+(size_t)f*v.count;sum+=w;
        }
        check(v.n && fabsf(sum-1)<.003,@"Invalid pose weights");
        float a[6];for(int i=0;i<6;i++){a[i]=rb_num2dbl(rb_ary_entry(args,i));check(isfinite(a[i]),@"Invalid camera");}
        v.yawC=cosf(a[0]);v.yawS=sinf(a[0]);v.tiltC=cosf(a[1]);v.tiltS=sinf(a[1]);v.bankC=cosf(a[2]);v.bankS=sinf(a[2]);
        float desired=a[3];check(desired>0 && desired<12000,@"Invalid figure scale");v.sunX=a[4];v.sunY=a[5];
        v.trainer=rb_num2int(rb_ary_entry(args,8));
        // Missing optional animation clock is nil in both packaged MRI and system Ruby.
        VALUE clock=rb_ary_entry(args,v.trainer?15:9);
        if(clock!=(VALUE)8)v.clock=rb_num2dbl(clock);
        if(!v.trainer){
            v.waterRing=option(args,10);v.joy=option(args,11);v.alarm=option(args,12);v.effort=option(args,13);
            v.pace=option(args,14);v.wet=option(args,15);v.dim=option(args,16);v.seed=option(args,17);
            v.vitality=rb_ary_entry(args,18)==(VALUE)8 ? 1.f : option(args,18);
        }
        const unsigned char *fixed=(const unsigned char *)m.data.contents+256;
        if(v.trainer){
            float head=rb_num2dbl(rb_ary_entry(args,9)),nod=rb_num2dbl(rb_ary_entry(args,10));
            v.headC=cosf(head);v.headS=sinf(head);v.nodC=cosf(nod);v.nodS=sinf(nod);
            v.neck=rb_num2dbl(rb_ary_entry(args,11));v.eyesX=rb_num2dbl(rb_ary_entry(args,12));
            v.eyesY=rb_num2dbl(rb_ary_entry(args,13));v.blink=rb_num2dbl(rb_ary_entry(args,14));
        }
        Bounds body={INFINITY,INFINITY,-INFINITY,-INFINITY},ground=body;
        for(unsigned i=0;i<v.count;i++){
            float x=0,y=0,z=0;
            for(int j=0;j<v.n;j++){const Pose p=keys[j][i];float w=v.weight[j]/2048;x+=p.x*w;y+=p.y*w;z+=p.z*w;}
            if(v.trainer){
                float w=fixed[i*16+11]/255.f,dy=y-v.neck;
                float ny=dy*v.nodC-z*v.nodS,nz=dy*v.nodS+z*v.nodC;
                float nx=x*v.headC+nz*v.headS;nz=-x*v.headS+nz*v.headC;
                x+=w*(nx-x);y+=w*(ny-dy);z+=w*(nz-z);
            }
            unsigned tag;memcpy(&tag,fixed+i*16+12,4);
            if(!v.trainer && ((tag>>16)&15)==1)continue; // The old painted flame has no body or shadow.
            float bx=v.bankC*x-v.bankS*y,by=v.bankS*x+v.bankC*y;
            float xx=bx*v.yawC+z*v.yawS,zz=-bx*v.yawS+z*v.yawC;
            include(&body,xx,zz*v.tiltS-by*v.tiltC);include(&ground,xx+v.sunX*by,zz*v.tiltS+v.sunY*by);
            unsigned kind=(fixed[i*16+14]&15);
            if(!v.trainer && (kind==2||kind==5||kind==7||((tag>>11)&31))){
                float margin=.075,sy=zz*v.tiltS-by*v.tiltC;
                include(&body,xx-margin,sy-margin);include(&body,xx+margin,sy+margin);
                float gx=xx+v.sunX*by,gy=zz*v.tiltS+v.sunY*by;
                include(&ground,gx-margin,gy-margin);include(&ground,gx+margin,gy+margin);
            }
        }
        bindPlumes(m,keys,&v,&body);
        if(v.waterRing>0.){include(&body,-.89f,-1.18f);include(&body,.89f,.44f);}
        float span=fmaxf(fmaxf(body.r-body.l,body.b-body.t),fmaxf(ground.r-ground.l,ground.b-ground.t)*.5);
        v.density=fminf(desired,1600/fmaxf(span,.001));float scale=v.density;
        Crop b=crop(body,scale),s=crop(ground,scale*.5);int needW=MAX(b.width,s.width),needH=b.height+2+s.height;
        int w=(needW+63)&~63,h=(needH+31)&~31;
        // Bitmap rows are Metal-blit aligned. Reuse a live actor's allocation
        // as its silhouette changes, without retaining a huge close-up forever.
        int oldW=rb_num2int(rb_ary_entry(args,6)),oldH=rb_num2int(rb_ary_entry(args,7));
        if(oldW>=w && oldW<=w+128 && oldW%64==0)w=oldW;
        if(oldH>=h && oldH<=h+96 && oldH%32==0)h=oldH;
        FieldTarget *t=target(w,h);
        MTLRenderPassDescriptor *p=[MTLRenderPassDescriptor renderPassDescriptor];
        p.colorAttachments[0].texture=t.color;p.colorAttachments[0].loadAction=MTLLoadActionClear;
        p.colorAttachments[0].clearColor=MTLClearColorMake(0,0,0,0);
        if(samples>1){p.colorAttachments[0].resolveTexture=t.resolved;p.colorAttachments[0].storeAction=MTLStoreActionMultisampleResolve;}
        else p.colorAttachments[0].storeAction=MTLStoreActionStore;
        p.depthAttachment.texture=t.depth;p.depthAttachment.loadAction=MTLLoadActionClear;p.depthAttachment.clearDepth=1;p.depthAttachment.storeAction=MTLStoreActionDontCare;
        id<MTLCommandBuffer> cb=[queue commandBuffer];id<MTLRenderCommandEncoder> e=[cb renderCommandEncoderWithDescriptor:p];
        [e setRenderPipelineState:pipeline];[e setDepthStencilState:depth];[e setFrontFacingWinding:MTLWindingCounterClockwise];
        [e setVertexBuffer:m.data offset:256 atIndex:0];[e setVertexBuffer:m.data offset:m.poses atIndex:1];
        [e setFragmentBuffer:m.data offset:m.materials atIndex:3];[e setFragmentTexture:m.texture atIndex:0];
        viewport(e,m,v,b,0);v.shadow=1;v.density*=.5;viewport(e,m,v,s,b.height+2);[e endEncoding];
        id<MTLBlitCommandEncoder> blit=[cb blitCommandEncoder];
        [blit copyFromTexture:t.resolved sourceSlice:0 sourceLevel:0 sourceOrigin:MTLOriginMake(0,0,0) sourceSize:MTLSizeMake(w,h,1)
                     toBuffer:t.pixels destinationOffset:0 destinationBytesPerRow:w*4 destinationBytesPerImage:w*h*4];
        [blit endEncoding];[cb commit];[cb waitUntilCompleted];check(cb.status==MTLCommandBufferStatusCompleted,cb.error.localizedDescription);
        if(v.emitters || v.waterRing>0.){
            uint8_t *rgba=t.pixels.contents;
            for(int row=0;row<b.height;row++)for(int col=0;col<b.width;col++){
                uint8_t *px=rgba+((NSUInteger)row*w+col)*4;unsigned a=px[3];if(!a||a==255)continue;
                for(int k=0;k<3;k++)px[k]=MIN(255,(px[k]*255+a/2)/a);
            }
        }
        VALUE out[]={rb_str_new(t.pixels.contents,(long)w*h*4),rb_int2inum(w),rb_int2inum(h),rb_float_new(scale),
                     rb_int2inum(b.left),rb_int2inum(b.top),rb_int2inum(b.width),rb_int2inum(b.height),
                     rb_int2inum(s.left),rb_int2inum(s.top),rb_int2inum(s.width),rb_int2inum(s.height)};
        return rb_ary_new_from_values(12,out);
    }
}
static VALUE clear(VALUE self){[models removeAllObjects];[targets removeAllObjects];return rb_int2inum(1);}
void Init_field_mesh(void) {
    VALUE m=rb_define_module("AzureFieldMesh");
    rb_define_singleton_method(m,"start",start,1);rb_define_singleton_method(m,"draw",draw,3);rb_define_singleton_method(m,"clear",clear,0);
}
