// Compile-time painter. Grid, scenery, navigation map and ground share coordinates.
// Nothing executable or third-party is generated in the public repo.
#include <algorithm>
#include <array>
#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <cstdint>
#include <fstream>
#include <string>
#include <vector>
#include <zlib.h>
using namespace std;
constexpr int W=320,H=224,N=36,C=16;
struct Site { int x,y; };
const Site places[]={{160,112},{61,117},{118,175},{138,38},{248,74},{245,160}};
struct Item { int x,y,i; };
vector<Item> props, nests;
char ground[H][W], zones[H][W];
bool occupied[H][W], reserved[H][W];
float sea[H][W], road[H][W];

uint32_t hashxy(int x,int y,uint32_t k=0) {
    uint32_t v=uint32_t(x)*374761393u+uint32_t(y)*668265263u+k;
    v=(v^(v>>13))*1274126177u;
    return v^(v>>16);
}
float mix(float a,float b,float t) { return a+(b-a)*t; }
float ease(float t){t=clamp(t,0.f,1.f);return t*t*(3-2*t);}
float noise(float x,float y){
    int i=floorf(x),j=floorf(y);
    float u=ease(x-i),v=ease(y-j);
    auto h=[](int a,int b){return (hashxy(a,b)&65535)/32768.f-1;};
    return mix(mix(h(i,j),h(i+1,j),u),mix(h(i,j+1),h(i+1,j+1),u),v);
}
float dist(int x,int y,Site p){return hypotf(x-p.x,y-p.y);}
void add(int x,int y,int i) {
    props.push_back({x,y,i});
    occupied[y][x]=true;
}
void path(initializer_list<Site> waypoints,float width=1.15f){
    Site a=*waypoints.begin();
    for(auto b:waypoints){
        float dx=b.x-a.x,dy=b.y-a.y,L=hypotf(dx,dy);
        for(int j=0;j<2*L;j++){
            float t=j/(2*L);
            float bend=sinf(t*3.14159f)*sinf(t*6.28318f+a.x)*min(3.f,L*.067f);
            float x=a.x+t*dx+bend*dy/L,y=a.y+t*dy-bend*dx/L;
            for(int v=y-5;v<=y+5;v++) for(int u=x-5;u<=x+5;u++)
                road[v][u]=max(road[v][u],width-hypotf(x-u,y-v));
        }
        a=b;
    }
}
// A connected Mystery Dungeon-style pocket on the west side of the island.
constexpr Site scarf={28,99};
const array<int,4> maze={23,96,52,123};
void labyrinth(){
    using Box=array<int,4>;
    Box rooms[]={{42,111,50,120},{42,98,49,104},{25,113,33,121},
                 {25,98,33,107},{36,107,39,112}};
    Box halls[]={{49,114,52,115},{46,104,47,111},{32,117,42,118},
                 {37,111,38,117},{38,102,39,107},{34,101,42,102},{28,107,29,113}};
    auto inside=[](int u,int v,Box a){return u>=a[0]&&v>=a[1]&&u<=a[2]&&v<=a[3];};
    path({{52,114},{60,115}},1.0);
    for(int y=maze[1];y<=maze[3];y++)for(int x=maze[0];x<=maze[2];x++){
        reserved[y][x]=true; zones[y][x]='1'; sea[y][x]=4;
        bool hall=false,room=false;
        for(auto a:halls)hall|=inside(x,y,a);
        for(auto a:rooms)room|=inside(x,y,a);
        road[y][x]=hall?1.f:room?-.2f+.47f*noise(x*.31,y*.31):-1.2f;
        if(!room && !hall){
            int choice=hashxy(x,y)%16;
            add(x,y,choice<8?4:choice<10?6:choice<12?0:choice==12?7:2);
        }
    }
    add(46,115,7);add(37,108,14);add(29,118,7);
    add(scarf.x,scarf.y,14);
    for(auto a:{Item{44,116,7},{44,100,6},{47,100,5},{31,117,8},
                {30,103,4},{27,101,5},{30,100,6}})
        nests.push_back(a);
}
void plan(){
    for(int y=0;y<H;y++) for(int x=0;x<W;x++){
        road[y][x]=-4;
        int z=0; float best=W;
        for(int i=0;i<6;i++){
            float d=dist(x,y,places[i])+9*noise(x*.037+i*3,y*.037);
            if(d<best){z=i; best=d;}
            if(dist(x,y,places[i])<11) reserved[y][x]=true;
        }
        zones[y][x]=char('0'+z);
        float coast=(1-hypotf((x-160)/150.f,(y-112)/104.f))*110 + 7*noise(x*.046,y*.046);
        float river=abs(x-(200+11*sinf(y*.095)+7*cosf(y*.052)))-2.6f;
        float pool=min(hypotf((x-169)*.64,y-107.5)-2.3,hypotf((x-148)*.74,y-117)-2.6);
        float lakes=22*(.72f+noise(x*.061,y*.061));
        if(reserved[y][x] || (x>=146&&x<=180&&y>=104&&y<=118)) lakes=22;
        // A sheltered inlet reaches right up to the lighthouse. The trail
        // to the ruins crosses it on a wooden pier.
        float inlet=hypotf(max(277-x,0)*0.56f,(y-157)*0.88f)-15.25f;
        sea[y][x]=min({coast,river,pool,lakes,inlet})+.34f*noise(x*.42,y*.42);
    }
    auto c=places[0];
    path({places[1],{88,100},{132,108},{150,112},c,{176,112},{187,99},{217,90},places[4]});
    path({places[3],{159,65},{167,83},{156,102},{156,109},c,{155,132},{133,152},places[2]});
    path({{176,112},{193,117},{212,134},{231,136},places[5]});
    path({places[1],{68,80},{98,61},places[3],{184,40},{218,51},places[4],
          {274,115},places[5],{199,177},{155,181},places[2],{88,168},{56,143},places[1]},.85);
    for(int i=0;i<6;i++){
        auto [x,y]=places[i];
        add(x-3,y,15); // landmarks keep a clear, safe landing beside the beacon
        if(i==0){
            add(x,y-2,8); add(x-7,y-2,12); add(x+4,y-1,13);
            add(x+4,y+3,14); add(x+4,y-3,2); add(x-7,y+3,0);
            add(x+8,y+4,2); add(x-4,y-5,1); add(x+1,y+6,4);
            add(x+3,y-2,5); add(x-5,y+4,5); add(x-8,y+5,0);
            add(x-10,y,0); add(x+10,y+3,5); add(x+11,y-2,6);
            occupied[y-2][x-1]=occupied[y-2][x+1]=true;
            for(int j=y-4;j<y+5;j++)for(int k=x+5;k<x+17;k++) reserved[j][k]=true;
        } else {
            add(x,y-3,i==1?11:i==5?10:9);
            add(x+4,y+2,14); add(x-5,y+4,13);
            for(int s:{-1,1}){
                add(x+s*4,y-4,i==1?2:7);
                if(i==5 && s>0)continue;
                add(x+s*7,y,i==3?6:i==1?2:i==2?3:4);
                add(x+s*5,y+5,6);
                add(x+s*8,y-6,i==1?2:i==2?3:1);
            }
        }
        for(int j=y-6;j<=y+6;j++) for(int k=x-6;k<=x+6;k++){
            road[j][k]=max(road[j][k],(i==0?2.1f:3.7f)-dist(k,j,places[i]));
        }
    }
    nests.push_back({172,112,0}); // gentle introductory fight
    labyrinth();
    for(int y=0;y<H;y++)for(int x=0;x<W;x++){
        float s=sea[y][x],r=road[y][x];
        char& g=ground[y][x];
        g=(r>=-.28f ? (s<.45?'=':'.') : s<-.84?'~':s<0?'w':'g');
        if(reserved[y][x]||occupied[y][x]||s<.35||r>-.66f)continue;
        int z=zones[y][x]-'0', h=hashxy(x,y)%1000;
        // Woodland thickets frame clearings. Two slits and natural gaps keep them permeable.
        float trees=.12f+.42f*noise(x*.114,y*.114)+.22f*noise(x*.042,y*.042);
        if(h<1000*trees && x%19 && y%17){
            int choices[6]={0,2,3,1,1,0};
            int i=choices[z];
            if(h%5==0)i=z==3||z==4?6: z==2?4:0;
            if(h%9==0)i=z==4?7:4;
            add(x,y,i);
        } else if(h>=964){
            add(x,y,h>994?6:h>986?(z==4?7:4):5);
        }
    }
    // Place campside loot and encounters only in walkable clearings connected to spawn.
    vector<Site> queue={c};
    bool reached[H][W]={}; reached[c.y][c.x]=true;
    for(size_t i=0;i<queue.size();i++){
        auto [x,y]=queue[i];
        for(Site d: {Site{-1,0},{1,0},{0,1},{0,-1}}){
            int u=x+d.x,v=y+d.y;
            if(u<=0||v<=0||u>=W-1||v>=H-1||reached[v][u]||occupied[v][u]||ground[v][u]=='~')continue;
            queue.push_back({u,v}); reached[v][u]=true;
        }
    }
    for(int y=8;y<H-8;y+=14)for(int x=8;x<W-8;x+=14){
        for(int n=0;n<32;n++){
            auto h=hashxy(x+n,y);
            int u=x+int(h%9)-4,v=y+int(h/113%9)-4;
            if(!reached[v][u]||reserved[v][u]||dist(u,v,{172,112})<9||sea[v][u]<1)continue;
            int clear=0;
            for(int j=v-2;j<=v+2;j++)for(int k=u-2;k<=u+2;k++)clear+=reached[j][k];
            if(clear<23)continue;
            if(h%5==1 && ground[v][u]=='g')add(u,v,14);
            else {
                nests.push_back({u,v,int(h%1000)+1});
                if(h%4==0 && reached[v-1][u+2]) nests.push_back({u+2,v-1,int(h%1000)+3});
            }
            break;
        }
    }
    ofstream out("island.json");
    out<<"{\"scarf\":["<<scarf.x<<","<<scarf.y<<"],\"maze\":["
       <<maze[0]<<","<<maze[1]<<","<<maze[2]<<","<<maze[3]<<"],\"places\":[";
    string sep;
    for(auto p:places){out<<sep<<"["<<p.x<<","<<p.y<<"]";sep=",";}
    for(auto name:{"props","nests"}){
        out<<"],\""<<name<<"\":[";sep="";
        for(auto p:(string(name)=="props"?props:nests)){out<<sep<<"["<<p.x<<","<<p.y<<","<<p.i<<"]";sep=",";}
    }
    for(auto name:{"tiles","zones","solid"}){
        out<<"],\""<<name<<"\":[";sep="";
        for(int j=0;j<H;j++){
            out<<sep<<"\"";
            for(int i=0;i<W;i++){
                char g=ground[j][i];
                out<<(name[0]=='t'?g:name[0]=='z'?zones[j][i]:(occupied[j][i]||g=='~')?'1':'0');
            }
            out<<"\"";sep=",\n";
        }
    }
    out<<"]}";
}

struct RGB { float r,g,b;
    RGB operator+(float v) const {return {r+v,g+v,b+v};}
};
RGB blend(RGB a,RGB b,float t){return {mix(a.r,b.r,t),mix(a.g,b.g,t),mix(a.b,b.b,t)};}
const RGB meadow[]={{128,185,90},{130,191,119},{210,149,72},{191,216,224},{99,165,129},{134,201,121}};
const RGB shade[]={{54,128,89},{35,134,112},{158,83,51},{137,163,199},{53,105,113},{54,156,126}};
const RGB blooms[]={{255,239,166},{255,186,200},{252,117,52},{223,240,255},{194,163,255},{255,236,153}};

// Tiny dependency-free RGB PNG writer using system zlib.
struct Canvas {
    int w,h;
    vector<unsigned char> bytes;
    Canvas(int w,int h):w(w),h(h),bytes(h*(3*w+1)){}
    void dot(int x,int y,RGB c){
        if(x<0||y<0||x>=w||y>=h)return;
        int pos=1+y*(3*w+1)+3*x;
        for(float v:{c.r,c.g,c.b})bytes[pos++]=clamp(int(v),0,255);
    }
    void save(const string& file){
        ofstream out(file,ios::binary);
        auto be=[&](uint32_t n){for(int s:{24,16,8,0})out.put(char(n>>s));};
        auto chunk=[&](const char* kind, const unsigned char *data,int size){
            be(size);out.write(kind,4);out.write((const char*)data,size);
            be(crc32(crc32(0,(const unsigned char*)kind,4),data,size));
        };
        out.write("\x89PNG\r\n\x1a\n",8);
        unsigned char head[13]={0,0,(uint8_t)(w>>8),(uint8_t)w,0,0,(uint8_t)(h>>8),(uint8_t)h,8,2};
        chunk("IHDR",head,13);
        uLong len=compressBound(bytes.size());
        vector<unsigned char> buf(len);
        if(compress2(buf.data(),&len,bytes.data(),bytes.size(),1)!=Z_OK)abort();
        chunk("IDAT",buf.data(),len);chunk("IEND",head,0);
        if(!out)abort();
    }
};
float sample(float a[][W],float x,float y){
    int k=clamp(int(x),0,W-2),j=clamp(int(y),0,H-2);
    return mix(mix(a[j][k],a[j][k+1],x-k),mix(a[j+1][k],a[j+1][k+1],x-k),y-j);
}
RGB base(float x,float y,int z){
    float n=.61f+.46f*noise(x*.20,y*.20)+.32f*noise(x*.49,y*.49)+.11f*noise(x*1.8,y*1.8);
    return blend(shade[z],meadow[z],n);
}
void ground_chunk(int cx,int cy){
    Canvas tex(C*N,C*N);
    for(int j=0;j<C*N;j++) for(int i=0;i<C*N;i++){
        int u=cx*C*N+i,v=cy*C*N+j,a=u/N,b=v/N;
        float x=u/float(N)-.5,y=v/float(N)-.5;
        float grain=int(hashxy(u,v)%11)-5;
        float grain2=noise(x*5,y*7)*9+grain;
        float s=sample(sea,x,y)+.065f*noise(x*3,y*3)+grain*.004;
        float r=sample(road,x,y)+.18f*noise(x*3,y*3)+.014f*grain;
        int z=zones[b][a]-'0';
        RGB c=base(x,y,z);
        for(int sign:{-1,1}) {
            int zz=zones[b][clamp(a+sign,0,W-1)]-'0';
            if(z!=zz)c=blend(c,base(x,y,zz),ease(sign*(x-a)*1.8f)*.5f);
            zz=zones[clamp(b+sign,0,H-1)][a]-'0';
            if(z!=zz)c=blend(c,base(x,y,zz),ease(sign*(y-b)*1.8f)*.5f);
        }
        RGB sand={237,208,145},path={217,179,112};
        if(z==3){sand={232,236,230}; path={184,174,157};}
        c=blend(c,sand,ease(1.25-s*(z==5?.26:1.1)));
        if(s<0){
            c=blend({91,209,199},{28,111,158},clamp(-s*.44f,0.f,1.f));
            float wave=noise(x*2.6,y*15);
            c=c+(wave>.7f?50:wave*10);
            if(s>-.10 || (s<-.32 && s>-.36) || (wave>0 && s<-.75&&s>-.8))c={198,245,221};
            grain2*=.45;
        } else {
            c=blend(c,blend(path,sand,ease(r+.1)),ease((r+.21f)*3.3f));
        }
        if(ground[b][a]=='='){
            int plank=u%8;
            c=(plank==0?RGB{112,71,55}:RGB{188,130,74})+(plank==1?33:0);
            if(plank==3 && (v%N==2||v%N==N-2))c={82,64,55};
        }
        tex.dot(i,j,c+(grain2+7*noise(x*1.4,y*1.8)));
    }
    // Little clusters of blades, pebbles and individual blossoms. Leave trails readable.
    for(int j=5;j<C*N-4;j+=6)for(int i=5;i<C*N-4;i+=6){
        int u=cx*C*N+i,v=cy*C*N+j;
        auto h=hashxy(u,v);
        float x=u/float(N)-.5,y=v/float(N)-.5;
        int z=zones[v/N][u/N]-'0';
        float r=sample(road,x,y);
        int k=i+int(h%5)-2,t=j+int((h>>8)%5)-2;
        if(sample(sea,x,y)<.42f)continue;
        if(r>-.05f){
            if(h%10==0){
                for(int e=0;e<1+int(h%4);e++){
                    tex.dot(k+e,t,{184,153,105});
                    tex.dot(k+e,t-1,{253,227,171});
                }
            }
            continue;
        }
        RGB b=base(x,y,z);
        bool garden=noise(x*.71,y*.71)>.28 || (z==0 && x>154 && x<165 && abs(y-112)<3.7);
        if(h%100>= (garden?86:46))continue;
        for(int d:{-1,0,1}){
            int size=1+int((h>>(9+4*d))%3)+(garden?1:0);
            for(int l=0;l<size;l++){
                int p=k+d*((l+1)/2+1);
                tex.dot(p,t-l,b+-22);
                tex.dot(p-1,t-l-1,l==size-1?b+37:b+10);
            }
        }
        if((garden && h%3==0) || h%67==0){
            RGB f=(h%5==0 ? RGB{255,240,217} : ((h%2==0&&z==0)?RGB{239,168,147}:blooms[z]));
            for(int dy=-1;dy<=1;dy++)for(int dx=-1;dx<=1;dx++)
                tex.dot(k+dx,t+dy-3,dx==0&&dy==0?RGB{232,149,60}:f+(dy<0?25:-4));
            tex.dot(k-2,t-3,f);tex.dot(k+2,t-3,f);
            tex.dot(k+3,t-1,f);tex.dot(k+4,t-1,f+29);
        }
    }
    tex.save(to_string(cx)+"_"+to_string(cy)+".png");
}
void atlas(){
    Canvas map(W*3,H*3);
    for(int y=0;y<H;y++)for(int x=0;x<W;x++){
        char g=ground[y][x];
        RGB p=base(x,y,zones[y][x]-'0');
        if(g=='.'||g=='=')p={244,215,156};
        else if(g=='~')p=blend({52,166,179},{17,55,85},ease(-sea[y][x]/13));
        else if(g=='w')p={116,216,203};
        else if(sea[y][x]<.8)p={219,208,149};
        else if(occupied[y][x]) p=blend(p,{19,54,56},.45f);
        for(int i=0;i<3;i++)for(int j=0;j<3;j++)map.dot(x*3+i,y*3+j,p+((int)(hashxy(x*3+i,y*3+j)%11)-5));
    }
    map.save("map.png");
}
int main(){
    plan();atlas();
    for(int cy=0;cy<H/C;cy++)for(int cx=0;cx<W/C;cx++)ground_chunk(cx,cy);
}
