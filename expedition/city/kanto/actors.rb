# Draw small, four-direction characters in engine pixel coordinates.
module Azure
  class InkActor
    EDGE=0x241f36
    WHITE=0xfff7e7
    SCARLET=0xe94845
    GOLD=0xfed374
    NAVY=0x263a62
    PINK=0xff749e
    # hair, shirt, eye, hair style, hat, details
    LOOK={
      ash:[0x28314a,0x316dbf,0x96523b,:points,:league,:vest],
      alt:[0x28314a,0x4480d3,0x96523b,:points,:wing,:vest],
      red:[0x6b3f34,SCARLET,0xb63341,:short,:ball,:vest],
      misty:[0xf87a27,0xffd453,0x26a290,:side,nil,:braces],
      brock:[0x613d35,0x7f9d41,EDGE,:spikes,nil,:vest],
      dawn:[0x315482,0x34314f,0x3d81ce,:long,:knit,:scarf],
      serena:[0xf2b451,PINK,0x479ed4,:bob,:felt,:bow],
      oak:[0xbfc3be,WHITE,0x614333,:brush,nil,:coat],
      delia:[0xa95137,PINK,0x92543a,:bun,nil,:shirt],
      jessie:[0xba345c,WHITE,0x49ab87,:wave,nil,:team],
      james:[0x9380cd,WHITE,0x53a578,:bob,nil,:team],
      game_boss:[0x302930,0x34394a,0x5b4241,:crop,nil,:coat],
      game_oak:[0xbfc3be,WHITE,0x614333,:brush,nil,:coat],
      boss:[0x393847,0xc65932,0x5b4241,:crop,nil,:coat],
      cynthia:[0xeeca73,0x38374c,0x9b9189,:cover,nil,:fur],
      blue:[0xa9633e,0x503a69,0x308479,:spikes,nil,:shirt],
      lance:[0xc94b50,0x3b4775,0x715984,:spikes,nil,:cape],
      may:[0x97523a,SCARLET,0x5689b8,:bob,:band,:vest],
      sam:[0x754b3e,WHITE,0x81513c,:points,nil,:shirt],
      father:[0x63534a,0x897759,EDGE,:brush,nil,:vest],
      boy:[0x28314a,0x67aa65,0x92543a,:points,nil,:shirt],
      molly:[0xc68342,PINK,0x65bac7,:bob,nil,:bow],
      max:[0x34537a,0x80ac59,0x513d32,:short,nil,:glasses],
      koko:[0xa5403a,0x758843,0x946640,:spikes,nil,:shirt]
    }
    def initialize
      @data=Array.new(64*80,0)
    end
    def mix(a,b,rate)
      [16,8,0].sum do |k|
        ((((a>>k)&255)*(1-rate)+((b>>k)&255)*rate).round<<k)
      end
    end
    def dark(c); mix(c,EDGE,0.38); end
    def light(c); mix(c,WHITE,0.39); end
    def block(c,x,y,w,h)
      return if w<=0 || h<=0 || x<0 || y<0 || x+w>64 || y+h>80
      (y...y+h).each { |v| @data.fill(c,64*v+x,w) }
    end
    def oval(c,x,y,w,h,edge=0)
      oval(EDGE,x,y,w+edge,h+edge) if edge>0
      (-h..h).each do |t|
        half=(w*Math.sqrt(1-(t.to_f/(h+0.4))**2)).round
        block(c,x-half,y+t,2*half+1,1)
      end
    end
    def poly(c,*coordinates)
      pts=coordinates.each_slice(2).to_a
      low,high=pts.map(&:last).minmax
      edges=(pts+[pts.first]).each_cons(2).to_a
      (low...high).each do |y|
        crossings=[]
        edges.each do |(a,b),(u,v)|
          crossings << (a+(y-b+0.5)*(u-a)/(v-b)).round if (y>=b)!=(y>=v)
        end
        crossings.sort.each_slice(2) { |x,u| block(c,x,y,u-x,1) }
      end
    end
    def bitmap
      out=Bitmap.new(64,80)
      colors=@data.uniq.to_h { |c| [c,c==0 ? 0 : 0xff000000|(c>>16)|(c&0xff00)|((c&255)<<16)] }
      out.raw_data=@data.map { |c| colors[c] }.pack('V*')
      out
    end
    def draw(id,d=0,step=0)
      hair,shirt,eyes,style,hat,f=LOOK.fetch(id)
      skin=[:brock,:father,:koko].include?(id) ? 0xd99462 : 0xffcf9c
      turn=[0,-1,1,0][d]
      x=32+turn*6
      # Feet move on their own arcs. Bags, cap brims and noses turn with the head.
      poly(EDGE,17,41,47,41,56,69,7,69) if f==:cape
      [-1,1].each do |s|
        foot=32+s*(turn==0 ? 6 : (step==0 ? 3 : 7))
        y=73+s*step*2
        block(EDGE,foot-5,59,10,y-57)
        block([:bow,:braces,:scarf].include?(f) ? skin : NAVY,foot-3,60,6,y-60)
        oval(id==:dawn ? PINK : dark(shirt),foot+turn*2,y,5,3,1)
        block(WHITE,foot-3+turn*2,y+1,7,1)
        elbow=32+s*13
        oval(dark(shirt),elbow,52-s*step,4,8,1)
        oval(id==:ash ? 0x44aa79 : skin,elbow,59-s*step*2,3,4,1)
      end
      block(EDGE,20,44,24,22)
      block(dark(shirt),21,46,22,18)
      block(shirt,23,46,18,16)
      block(f==:braces ? 0x559ecd : NAVY,21,61,22,4)
      if d==3
        oval(dark(shirt),32,55,10,9,1)
        block(light(shirt),25,50,14,3)
        block(GOLD,35,55,4,2)
      else
        case f
        when :vest,:coat
          block(id==:brock ? 0xf98d39 : EDGE,x-4,45,8,16)
          poly(WHITE,x-9,43,x+9,43,x,51)
          block(GOLD,23,56,3,2)
        when :fur
          oval(EDGE,32,49,16,5)
          oval(GOLD,x,54,2,2)
        when :braces
          [26,37].each { |u| block(SCARLET,u,46,2,15) }
        when :team
          block(SCARLET,x-4,50,3,9)
          oval(SCARLET,x,53,4,3)
          block(WHITE,x-1,52,3,2)
          poly(SCARLET,x-2,55,x+1,55,x+5,60,x+2,60)
        when :bow,:scarf
          poly(f==:scarf ? PINK : 0xc53252,22,57,42,57,47,64,17,64)
          if f==:scarf
            oval(PINK,32,46,14,4)
            block(PINK,36,47,5,9)
          else
            poly(0x3177bc,x-5,50,x+6,54,x+6,49,x-5,55)
            oval(GOLD,x,52,1,1)
          end
        end
      end
      # Hair silhouette behind the face
      if [:side,:bun].include?(style)
        u=style==:bun ? 25 : 51
        oval(dark(hair),u,14,10,11,1)
        oval(hair,u-1,11,9,8)
        block(light(hair),u-4,5,5,2)
        block(GOLD,u-5,15,3,7)
      elsif [:long,:wave,:cover,:bob].include?(style)
        h=style==:bob ? 49 : 58
        poly(EDGE,14,25,49,23,54,h,44,h+1,38,43,26,43,18,h,10,h-2)
        poly(dark(hair),16,25,47,23,52,h-1,46,h,38,42,26,42,17,h-1,12,h-3)
        poly(hair,48,25,49,47,45,51,44,27)
        oval(hair,49,33,10,21,1) if style==:wave
      end
      oval(dark(hair),32,26,20,19,1)
      oval(hair,32,22,19,14)
      if [:points,:spikes,:brush].include?(style)
        top=style==:spikes ? 2 : 9
        [14,21,29,37,42].each_with_index do |i,j|
          tip=[7,19,28,43,56][j]
          poly(EDGE,i-2,24,tip,top+(j-2).abs*4,i+12,24)
          poly(hair,i,23,tip,top+3+(j-2).abs*4,i+10,23)
        end
        poly(hair,14,20,5,31,17,30)
        poly(hair,47,20,58,31,47,30)
      end
      unless d==3
        oval(dark(skin),x,33,15,13,1)
        oval(skin,x,33,15,11)
        [-1,1].each do |s|
          u=x+s*7
          block(dark(hair),u-3,26,7,1)
          if id==:brock || id==:father
            block(EDGE,u-3,33,7,1)
            block(EDGE,u+s*3,32,2,1)
          else
            oval(WHITE,u,33,4,5)
            oval(EDGE,u+turn,33,3,5)
            block(eyes,u-2+turn,34,5,3)
            block(WHITE,u-2+turn,30,2,3)
            block(light(eyes),u+1+turn,36,1,1)
            block(EDGE,u-3,28,7,2)
          end
          block(mix(skin,SCARLET,0.4),u-2,39,5,1)
          if [:ash,:alt].include?(id)
            block(EDGE,u+s*3,39,1,2)
            block(EDGE,u+s*3-2,38,1,2)
          end
        end
        block(0x914550,x-2,41,5,1)
        block(WHITE,x-1,42,3,1) unless [:boss,:red,:lance].include?(id)
        if [:spikes,:crop,:brush].include?(style)
          block(hair,x-11,18,22,5)
          block(light(hair),24,14,14,2)
        else
          poly(hair,15,20,31,13,49,18,48,36,41,24,38,27,35,22,29,31,28,23,23,27,23,23,15,36)
          block(light(hair),22,16,9,2)
        end
        if style==:cover
          poly(hair,24,11,49,19,48,51,33,29)
          poly(light(hair),31,12,44,18,48,43)
          [13,50].each { |u| oval(EDGE,u,22,4,9); block(GOLD,u-2,21,5,2) }
        end
        [16,48].each { |u| oval(0x46edaa,u,39,2,3,1) } if id==:jessie
        block(dark(hair),x-3,31,7,2) if f==:glasses
      end
      if hat
        base=hat==:knit ? WHITE : SCARLET
        oval(dark(base),32,14,21,11,1)
        oval(base,31,13,20,10)
        block(light(base),20,7,10,2)
        if hat==:felt
          block(EDGE,12,15,40,5)
          oval(SCARLET,32,21,26,3,1)
        else
          brim=hat==:knit ? WHITE : dark(base)
          oval(brim,32+turn*4,21,22,3,1)
          block(light(brim),x-11,21,23,1)
          unless d==3
            if [:league,:wing].include?(hat)
              poly(WHITE,x-13,20,x-10,8,x,4,x+10,8,x+13,20)
              poly(0x318957,x-7,17,x+3,9,x+6,11,x-1,15,x+5,15,x+4,18,x-7,18)
              block(0x318957,x+5,12,2,2) if hat==:wing
            else
              oval(hat==:knit ? PINK : WHITE,x,15,7,6)
              block(base,x-8,16,17,5)
              oval(NAVY,x,16,3,3)
              oval(WHITE,x,16,2,2)
            end
          end
        end
      end
      bitmap
    end
    # Reborn 19 ships through generation VII.
    def dada
      fur=0x39374f; gray=0x908f99; leaf=0x4cbd6b
      oval(fur,31,42,17,21,2)
      [-1,1].each do |s|
        x=31+21*s
        oval(fur,x,50,7,19,1)
        [51,56].each { |y| block(leaf,x-7,y,15,3) }
        oval(EDGE,31+10*s,65,6,12)
      end
      oval(gray,31,42,12,10)
      poly(PINK,18,22,50,25,56,37,26,33,5,50)
      oval(fur,31,19,15,13,2)
      [-1,1].each do |s|
        x=31+7*s
        poly(EDGE,x-s*4,14,x+s*9,1,x+s*7,17)
        oval(SCARLET,x,19,3,4)
        block(WHITE,x,17,2,2)
        poly(gray,31,19,x+s*7,10,x+s*4,15)
        block(WHITE,x,26,2,4)
      end
      oval(gray,31,24,7,4)
      block(EDGE,27,23,9,2)
      bitmap
    end
  end
end
