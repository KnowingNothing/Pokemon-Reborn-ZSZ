// Paint the city at build time. The Ruby plan is the source for paths,
// collision and quest markers. Street tiles are continuous across chunks.
#include "paint.h"
constexpr int W=192,H=192,N=44,C=16;
string tile[H],wall[H],region[H];
const RGB stones[]={{91,99,115},{120,133,143},{87,92,103},{86,114,110},
                    {99,127,143},{97,118,127},{119,108,125},{94,87,94},{66,83,95}};
const RGB gold={231,168,74},white={193,198,183},rail={43,47,57},lake={28,72,91};
RGB paint(int u,int v){
    int a=u/N,b=v/N,z=region[b][a]-'0';
    char k=tile[b][a]; RGB col=stones[z];
    int x=u%N,y=v%N;
    float grain=int(hashxy(u,v)%13)-6;
    float n=noise(u*.004f,v*.004f)+0.47f*noise(u*.021f,v*.02f);
    if(k=='#')return RGB{15,26,41}+(n*4+grain*.3);
    if(k=='~'){
        float r=noise(u*.024f,v*.26f);
        col=(b>154 ? RGB{30,51,72} : lake)+(n*11+(r>.74f?48:r*14));
        if(b>0 && tile[b-1][a]!='~' && y<14)col=rail+((y%9==3)?17:0);
        return col+grain;
    }
    if(k=='t'){
        col=x%11<6?RGB{95,68,61}:RGB{53,56,65};
        int edge=abs(y-N/2);
        if(edge>=12&&edge<=16)col=rail+(edge==16?92:edge==15?50:-14);
    }else if(k=='d'){
        col=RGB{113,89,77}+float(y%11==0?-35:y%11==1?17:0);
    }else if(k=='.'){
        int X=abs(a%32-16),Y=abs((b+4+12)%24-12);
        col={53,69,86};
        if((X==0&&Y>5&&abs(x-22)<2&&v%106<61)||
           (Y==0&&X>5&&abs(y-22)<2&&u%106<61))col=gold;
        if((X<=2&&Y==4&&x%22<12&&abs(y-22)<21)||
           (Y<=2&&X==4&&y%22<12&&abs(x-22)<21))col=white;
        if((x==2&&tile[b][a-1]=='p')||(y==2&&tile[b-1][a]=='p')||
           (x==41&&tile[b][a+1]=='p')||(y==41&&tile[b+1][a]=='p'))col=white+-21;
        if(X==1&&b%7==0){
            int d=hypot(x-22,y-22);
            if(d<16)col=rail+(d==15?38:d==12?21:(x+y)%5==0?8:-4);
        }
    }else{
        if(k=='p')col=col+12;
        int sw=z==1?44:k=='p'?22:29;
        int sh=z==1?44:k=='p'?22:16;
        if(k=='v'){col=RGB{76,112,98};sw=29;sh=23;}
        int X=u+(v/sh%2)*(sw/2);
        int r=X%sw,t=v%sh;
        col=col+(int(hashxy(X/sw,v/sh)%15)-7);
        if(!t||!r)col=col+-17;
        if(t==1||r==1)col=col+12;
        if(k=='v'&&(n>.12f||(n>0&&r<2)))col=blend(col,{39,107,70},.53f);
        if(k=='c'){
            float dx=u/float(N)-(a<60?32:160)-.5f;
            float dy=v/float(N)-(a<60?57:34)-.5f;
            col=blend(col,a<60 ? RGB{89,75,46} : RGB{25,103,98},.52f);
            float d=hypotf(dx,dy);
            if(abs(d-2.8f)<.030 || abs(d-.7f)<.04 || (d>.69 && abs(dy)<.03 && abs(dx)<7)
              || (abs(abs(dy)-4.f)<.04 && abs(dx)<7) || (abs(abs(dx)-7.f)<.04 && abs(dy)<4))
                col=a<60 ? gold : RGB{113,234,197};
        }
        if(k=='b'&&((y>35 && b<H-1 && tile[b+1][a]=='t') ||
                      (y<9 && b && tile[b-1][a]=='t')))col=gold+(int(u%5)*-9);
        if(z==8 && (b==168||b==182))col=rail;
    }
    // Wet flagstones reflect a narrow column of warm or neon light.
    float puddle=noise(u*.019f,v*.051f)+.71f*noise(u*.008f,v*.028f)+grain*.009f;
    if(puddle>.53f){
        float flicker=noise(u*.05f,v*.72f);
        float stripes=noise(u*.04f+flicker*.38f,v*.003f);
        RGB glow=stripes>.4?gold:stripes<-.44?RGB{90,215,236}:RGB{45,70,102};
        col=blend(col,glow,.53f+flicker*.18f);
        if(puddle<.56f) col=col+27;
    }
    if(b>0&&wall[b-1][a]=='1' && tile[b-1][a]!='~')col=col+(y/float(N)-1)*16;
    return col+(n*16+grain+noise(u*.11f,v*.11f)*3);
}
int main(){
    ifstream f("layout.txt");
    for(auto a:{tile,wall,region})for(int i=0;i<H;i++)if(!(f>>a[i])||a[i].size()!=W)return 1;
    Canvas map(W*3,H*3);
    for(int y=0;y<H;y++)for(int x=0;x<W;x++){
        char k=tile[y][x];
        RGB col=stones[region[y][x]-'0']+18;
        if(k=='~'||k=='#') col=lake;
        else if(wall[y][x]=='1') col=col+-56;
        else if(k=='.') col={186,167,143};
        for(int i=0;i<9;i++)map.dot(x*3+i%3,y*3+i/3,col);
    }
    map.save("map.png");
    for(int j=0;j<H/C;j++)for(int i=0;i<W/C;i++){
        Canvas c(C*N,C*N);
        for(int y=0;y<C*N;y++)for(int x=0;x<C*N;x++)
            c.dot(x,y,paint(i*C*N+x,j*C*N+y));
        c.save(to_string(i)+"_"+to_string(j)+".png");
    }
}
