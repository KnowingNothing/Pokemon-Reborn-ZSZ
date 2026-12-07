/* A small Ruby extension for the embedded mkxp MRI. Use only exported Ruby
 * methods, with no dependency on the interpreter's private object layout. */
#include <stdint.h>
#include <stdlib.h>
#include <string.h>
#include <math.h>

typedef uintptr_t VALUE;
typedef uintptr_t ID;
extern VALUE rb_define_module(const char *);
extern VALUE rb_define_module_under(VALUE,const char *);
extern void rb_define_singleton_method(VALUE,const char *,VALUE (*)(),int);
extern VALUE rb_ary_new_from_values(long,const VALUE *);
extern char *rb_string_value_ptr(VALUE *);
extern VALUE rb_str_new(const char *,long);
extern VALUE rb_int2inum(long);
extern int rb_num2int(VALUE);
extern double rb_num2dbl(VALUE);
extern ID rb_intern(const char *);
extern VALUE rb_funcall(VALUE,ID,int,...);
extern VALUE rb_eArgError;
extern void rb_raise(VALUE,const char *,...);

typedef unsigned char Pixel;
typedef struct { double x,y,rx,ry; } Eye;
typedef struct {
    int w,h,side,eyes;
    double crown,cx,size;
    Eye eye[2];
} Face;
static ID bytesize;
static int length(VALUE str) { return rb_num2int(rb_funcall(str,bytesize,0)); }
static double bound(double x,double lo,double hi) { return fmax(lo,fmin(x,hi)); }
static double fade(double x) { x=bound(x,0,1); return x*x*(3-2*x); }
static double luminance(const Pixel *p) { return .27*p[0]+.55*p[1]+.18*p[2]; }
static int skin(const Pixel *p) {
    return p[3]>170 && p[0]>100 && p[0]>p[1]+7 && p[1]>p[2]+6 && p[0]-p[1]<107;
}
static const Pixel *at(const Pixel *data,int stride,int x,int y) { return data+4*(stride*y+x); }

/* A crowned head makes a larger connected silhouette than a raised wrist.
 * We locate the eye line inside skin near this crown, then require dark ink
 * against a lit sclera. Closed eyes, hair and opaque lenses keep their ink. */
static void locate_eyes(Face *f,const Pixel *img,int stride,int width,int height) {
    const double s=f->size;
    double weight=0,fx=0,fy=0;
    int l=(int)fmax(1,f->cx-s*.66),r=(int)fmin(width-2,f->cx+s*.66);
    int t=(int)fmax(1,f->crown+s*.26),b=(int)fmin(height-2,f->crown+s*1.04);
    for(int y=t;y<=b;y++)for(int x=l;x<=r;x++)if(skin(at(img,stride,x,y))) {
        double k=1.0-fmin(.86,fabs(y-(f->crown+.65*s))/s);
        fx+=k*x;fy+=k*y;weight+=k;
    }
    if(weight<s*s*.034)return;
    fx/=weight;fy/=weight;
    double expected=fy-.11*s;
    int eyes=f->side ? 1 : 2;
    for(int e=0;e<eyes;e++) {
        double center=fx+(f->side ? -.10 : (e ? .18 : -.18))*s, best=0;
        Eye found={0};
        int radius=(int)fmax(2,round(s*.10));
        for(int y=(int)fmax(t,expected-s*.135);y<=fmin(b,expected+s*.135);y++)
            for(int x=(int)fmax(l,center-s*.14);x<=fmin(r,center+s*.14);x++) {
                const Pixel *p=at(img,stride,x,y);
                if(p[3]<180 || luminance(p)>150)continue;
                int lights=0,sk=0;
                double light=0;
                for(int dy=-radius;dy<=radius;dy++)for(int dx=-radius;dx<=radius;dx++) {
                    int xx=x+dx,yy=y+dy;
                    if(xx<0||yy<0||xx>=width||yy>=height)continue;
                    const Pixel *n=at(img,stride,xx,yy);
                    if(n[3]>190 && n[1]>130 && n[2]>120 && luminance(n)>luminance(p)+56 &&
                       (n[0]-n[2]<73 || n[1]-n[2]<16)) {
                        lights++;
                        light+=1.0/(1+abs(dy));
                    }
                    if(skin(n))sk++;
                }
                if(lights<2||sk<3)continue;
                double score=(190-luminance(p))*(1+fmin(12,light)*.35)/
                    (1+4*fabs(x-center)/s+8*fabs(y-expected)/s);
                if(score>best){best=score;found=(Eye){x,y,s*.131,s*.11};}
            }
        if(best)f->eye[f->eyes++]=found;
    }
}

static VALUE prepare(VALUE self,VALUE bytes,VALUE stridev,VALUE offsetv,VALUE widthv,
                     VALUE heightv,VALUE sizev,VALUE facingv) {
    const int stride=rb_num2int(stridev),off=rb_num2int(offsetv),w=rb_num2int(widthv);
    const int h=rb_num2int(heightv),facing=rb_num2int(facingv);
    double size=bound(rb_num2dbl(sizev),12,144);
    int n=length(bytes);
    if(w<=0||w>1024||h<=0||h>1024||stride<w||stride>8192||off<0||off>stride-w||
       (int64_t)4*stride*h>n)rb_raise(rb_eArgError,"Invalid field cel");
    const Pixel *img=(Pixel*)rb_string_value_ptr(&bytes)+4*off;
    int top=h,bottom=0;
    for(int y=0;y<h;y++)for(int x=0;x<w;x++)if(at(img,stride,x,y)[3]>60){
        if(y<top)top=y;
        bottom=y;
    }
    if(top>=bottom)rb_raise(rb_eArgError,"Empty field cel");
    /* Sum alpha by column to separate the crown from hands on the toss cel. */
    int cols[1024]={0},limit=(int)fmin(h,top+size*.86);
    for(int y=top;y<limit;y++)for(int x=0;x<w;x++)
        if(at(img,stride,x,y)[3]>70)cols[x]+=limit-y;
    int half=(int)(size*.39),sum=0,best=-1,axis=0;
    for(int x=0;x<w;x++) {
        sum+=cols[x];
        if(x>2*half)sum-=cols[x-2*half-1];
        if(sum>best){best=sum;axis=x-half;}
    }
    int crown=h;
    for(int x=(int)fmax(0,axis-half);x<=fmin(w-1,axis+half);x++)
        for(int y=top;y<limit;y++)if(at(img,stride,x,y)[3]>70){if(y<crown)crown=y;break;}
    if(crown==h)crown=top;
    int cut=(int)fmin(h-1,ceil(crown+size*1.49));
    int left=w,right=0;
    for(int y=0;y<cut;y++)for(int x=0;x<w;x++)if(at(img,stride,x,y)[3]){
        if(x<left)left=x;
        if(x>right)right=x;
    }
    int pad=(int)ceil(size*.24)+2;
    int x0=(int)fmax(0,left-pad),y0=(int)fmax(0,top-pad);
    int cw=(int)fmin(w-x0,ceil((right+pad+1-x0)/8.)*8);
    int ch=cut-y0;
    Face f={0};f.w=cw;f.h=ch;f.cx=axis;f.crown=crown;f.size=size;f.side=(facing==1);
    if(facing==0||facing==1)locate_eyes(&f,img,stride,w,h);
    f.cx-=x0;f.crown-=y0;
    for(int i=0;i<f.eyes;i++){f.eye[i].x-=x0;f.eye[i].y-=y0;}
    VALUE patch=rb_str_new(NULL,(long)sizeof(Face)+4*cw*ch);
    Pixel *dest=(Pixel*)rb_string_value_ptr(&patch);
    memcpy(dest,&f,sizeof(Face));
    /* Reacquire the source after allocating the result in the interpreter. */
    img=(Pixel*)rb_string_value_ptr(&bytes)+4*off;
    for(int row=0;row<ch;row++)memcpy(dest+sizeof(Face)+row*4*cw,at(img,stride,x0,y0+row),4*cw);
    VALUE result[]={rb_int2inum(x0),rb_int2inum(y0),rb_int2inum(cw),rb_int2inum(ch),patch};
    return rb_ary_new_from_values(5,result);
}

static void sample(const Pixel *src,int w,int h,double x,double y,Pixel *out) {
    if(x<0||y<0||x>w-1||y>h-1){memset(out,0,4);return;}
    int ix=(int)x,iy=(int)y,xx=ix+(ix+1<w),yy=iy+(iy+1<h);
    double u=x-ix,v=y-iy;
    const Pixel *a=at(src,w,ix,iy),*b=at(src,w,xx,iy),*c=at(src,w,ix,yy),*d=at(src,w,xx,yy);
    double wa=(1-u)*(1-v)*a[3],wb=u*(1-v)*b[3],wc=(1-u)*v*c[3],wd=u*v*d[3],alpha=wa+wb+wc+wd;
    if(alpha<.5){memset(out,0,4);return;}
    for(int i=0;i<3;i++)out[i]=(Pixel)((a[i]*wa+b[i]*wb+c[i]*wc+d[i]*wd)/alpha+.5);
    out[3]=(Pixel)(alpha+.5);
}

/* Close-ups keep their full-resolution cel. Only the small, hand-registered
 * eye regions are uploaded as a transparent overlay over the original. */
static VALUE portrait(VALUE self,VALUE bytes,VALUE wv,VALUE hv,VALUE x1,VALUE y1,
                      VALUE x2,VALUE y2,VALUE rxv,VALUE ryv) {
    int w=rb_num2int(wv),h=rb_num2int(hv);
    if(w<1||h<1||w>1024||h>1024||length(bytes)!=4*w*h)
        rb_raise(rb_eArgError,"Invalid portrait dimensions");
    Face f={0};
    double rx=bound(rb_num2dbl(rxv)*w*.01,1,w*.2),ry=bound(rb_num2dbl(ryv)*h*.01,1,h*.2);
    double ax=bound(rb_num2dbl(x1)*w*.01,0,w-1),ay=bound(rb_num2dbl(y1)*h*.01,0,h-1);
    double bx=bound(rb_num2dbl(x2)*w*.01,0,w-1),by=bound(rb_num2dbl(y2)*h*.01,0,h-1);
    f.eyes=bx>0 ? 2 : 1;
    if(f.eyes==1){bx=ax;by=ay;}
    int left=(int)fmax(0,floor(fmin(ax,bx)-rx*1.55-3)),top=(int)fmax(0,floor(fmin(ay,by)-ry*2.65-3));
    f.w=(int)fmin(w-left,ceil(fmax(ax,bx)+rx*1.55+4-left));
    f.h=(int)fmin(h-top,ceil(fmax(ay,by)+ry*2.65+4-top));
    f.eye[0]=(Eye){ax-left,ay-top,rx,ry};f.eye[1]=(Eye){bx-left,by-top,rx,ry};
    VALUE patch=rb_str_new(NULL,sizeof(Face)+4*f.w*f.h);
    Pixel *dest=(Pixel*)rb_string_value_ptr(&patch);
    const Pixel *img=(Pixel*)rb_string_value_ptr(&bytes);
    memcpy(dest,&f,sizeof(Face));
    for(int y=0;y<f.h;y++)memcpy(dest+sizeof(Face)+y*4*f.w,at(img,w,left,top+y),4*f.w);
    VALUE result[]={rb_int2inum(left),rb_int2inum(top),rb_int2inum(f.w),rb_int2inum(f.h),patch};
    return rb_ary_new_from_values(5,result);
}

/* Inverse-sample the original cel. The neck is pinned and the jaw, nose and
 * fringe have different travel, so a glance reads in both profile and front
 * view. The expression uses the pose's own iris, cheek and upper eyelid. */
static VALUE render(VALUE self,VALUE patch,VALUE hxv,VALUE hyv,VALUE exv,VALUE eyv,VALUE blinkv) {
    int n=length(patch);
    if(n<(int)sizeof(Face))rb_raise(rb_eArgError,"Invalid face");
    Face f;memcpy(&f,rb_string_value_ptr(&patch),sizeof(Face));
    if(f.w<1||f.w>1024||f.h<1||f.h>1024||f.eyes<0||f.eyes>2||
       n!=(int)sizeof(Face)+f.w*f.h*4)rb_raise(rb_eArgError,"Invalid face dimensions");
    double hx=bound(rb_num2dbl(hxv),-1,1),hy=bound(rb_num2dbl(hyv),-1,1);
    double ex=bound(rb_num2dbl(exv),-1,1),ey=bound(rb_num2dbl(eyv),-1,1);
    double blink=bound(rb_num2dbl(blinkv),0,1),s=f.size;
    VALUE rendered=rb_str_new(NULL,f.w*f.h*4);
    Pixel *out=(Pixel*)rb_string_value_ptr(&rendered);
    const Pixel *src=(Pixel*)rb_string_value_ptr(&patch)+sizeof(Face);
    for(int y=0;y<f.h;y++)for(int x=0;x<f.w;x++) {
        double v=s ? (y-f.crown)/s : 0,u=s ? (x-f.cx)/s : 0;
        double neck=1-fade((v-.60)/.85);
        double mask=neck*(1-fade((fabs(u)-.54)/.55));
        Pixel *p=out+4*(y*f.w+x);
        if(mask<.0001){memcpy(p,at(src,f.w,x,y),4);continue;}
        double mid=1-fmin(1,fabs(u)*1.6);
        double sx=x-s*mask*(hx*(.075+.092*mid)+hy*(f.side ? .122 : .012)*(1.02-v));
        double sy=y-s*mask*(hy*(.055+.16*fade((v+.1)/.93)-(f.side ? .24*u : 0))+hx*.10*u);
        int in_eye=0;
        for(int i=0;i<f.eyes;i++) {
            Eye e=f.eye[i];
            double dx=(sx-e.x)/e.rx,dy=(sy-e.y)/e.ry;
            /* Map the intact eye opening into a narrowing strip. Above and
             * below it the original brow and cheek stretch to meet the lash.
             * All three intervals are monotone, including at full closure. */
            double across=1-fade((fabs(dx)-.52)/.90);
            if(across<=0 || fabs(dy)>=2.6)continue;
            in_eye=1;
            double close=blink*across;
            double top=-1.04+1.37*close,bottom=1.04-.64*close;
            if(dy<top)dy=-2.6+(dy+2.6)*(2.6-1.04)/(top+2.6);
            else if(dy<=bottom)dy=-1.04+(dy-top)*2.08/(bottom-top);
            else dy=1.04+(dy-bottom)*(2.6-1.04)/(2.6-bottom);
            sy=e.y+e.ry*dy;
            double iris=across*(1-fade((fabs(dy)-.28)/1.04));
            sx-=ex*e.rx*.18*iris;
            sy-=ey*e.ry*.13*iris;
            break;
        }
        if(!s&&!in_eye)memset(p,0,4);
        else sample(src,f.w,f.h,sx,sy,p);
    }
    return rendered;
}

void Init_face_pose(void) {
    VALUE m=rb_define_module_under(rb_define_module("Azure"),"FacePose");
    bytesize=rb_intern("bytesize");
    rb_define_singleton_method(m,"prepare",(VALUE (*)())prepare,7);
    rb_define_singleton_method(m,"portrait",(VALUE (*)())portrait,9);
    rb_define_singleton_method(m,"render",(VALUE (*)())render,6);
}
