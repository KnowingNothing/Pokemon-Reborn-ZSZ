#pragma once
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
struct RGB { float r,g,b;
    RGB operator+(float v) const {return {r+v,g+v,b+v};}
};
RGB blend(RGB a,RGB b,float t){return {mix(a.r,b.r,t),mix(a.g,b.g,t),mix(a.b,b.b,t)};}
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
