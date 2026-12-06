module Azure
  class Canvas
    PLANET_ART='Expedition/city/globe/'
    # Build the transparent windows only on changes to discovery state. No
    # world progress is stored in a bitmap. Older saves derive the same windows.
    def stratus
      token=@scene.shade_token
      return @cirrus if @shade_id==token
      @shade_id=token
      fog=file(PLANET_ART+'cloud')
      w,h=fog.width,fog.height
      pixels=fog.raw_data
      token.each do |p,stage|
        next if stage==:lost
        u,v=p.uv
        x=(u*w).round;y=(v*h).round
        sky=p.layer==:sky
        radius=case stage
          when :visited then sky ? 237 : 140
          when :open then sky ? 174 : 97
          else sky ? 113 : 70
        end
        # Scan only the circles, with an irregular edge given by the cloud.
        r2=radius**2
        strength=stage==:signal ? 0.79 : 1.0
        ([0,y-radius].max..[h-1,y+radius].min).each do |j|
          dy=(y-j)**2
          range=Math.sqrt(r2-dy).to_i
          (x-range..x+range).each do |i|
            addr=4*(w*j+i%w)
            density=pixels.getbyte(addr+2)
            inside=(1-(dy+(x-i)**2).to_f/r2)*(2.16-density/322.0)
            f=1.0-strength*[inside,1.0].min
            pixels.setbyte(addr+3,(pixels.getbyte(addr+3)*f).to_i)
          end
        end
      end
      @cirrus ||= Bitmap.new(w,h)
      @cirrus.raw_data=pixels
      @cirrus
    end
    def planet
      m=@scene.compass
      z=MENU
      top,mid=City::Compass::TOP,City::Compass::MID
      button(:surface,0,top,W,City::Compass::HEIGHT)
      c=m.earth? ? AQUA : 0xe3baff
      background=file(PLANET_ART+(m.earth? ? 'earth' : 'cosmos'))
      w=m.width;h=m.height
      v=mid+(0.5-m.y)*h
      for i in (m.earth? ? [-1,0,1] : [0])
        u=W/2+(i+0.5-m.x)*w
        next if u+w/2<-25 || u-w/2>W+25
        put(background,u,v,w+1,h,z+1)
        drift=m.scale*5*Math.sin(@clock*0.27)
        put(stratus,u+drift,v,w+2,h,z+2,nil,nil,m.earth? ? 227 : 134)
        put(stratus,u-drift,v,w+1,h,z+3,nil,0x142141,m.earth? ? 36 : 161)
      end
      if m.earth?
        # Meridian labels, routes and names remain upright when panning.
        [[:reborn,:homeport]].each do |a,b|
          next unless @g.port_found?(City::PORTS[b])
          p1=City::PORTS[a].uv;p2=City::PORTS[b].uv
          (1..23).each do |i|
            t=i/24.0
            u,v=m.project((1-t)*p1[0]+t*p2[0],(1-t)*p1[1]+t*p2[1]-Math.sin(t*Math::PI)*0.043)
            mark(:disc,u,v,6,6,INK,z+5,178)
            mark(:disc,u,v,4,4,GOLD,z+6,156+98*((i+@clock*9)%9)/9)
          end
        end
        [[175,1,'太  平  洋'],[79,-25,'印  度  洋'],[-37,12,'大 西 洋'],[64,80,'北 冰 洋']].each do |lon,lat,t|
          u,v=m.project(((lon+26)%360)/360.0,(90-lat)/180.0)
          label(u,v,t,21,WHITE,:center,z+5,false,true,183) if u.between?(68,W-68)
        end
      end
      # Draw the selection last. Locked nodes expose neither the name nor
      # the destination action. Geographical information is not an unlock.
      pins=@scene.shade_token
      pins.each do |p,stage|
        planet_mark(m,p,stage,c) unless p==m.port
      end
      planet_mark(m,m.port,@g.visibility(m.port),c)
      planet_legend(m,c)
    end
    def planet_mark(m,p,stage,hue)
      u,v=m.project(*p.uv)
      return unless u.between?(-9,W+9) && v.between?(86,709)
      selected=m.port==p
      here=p.key==@g.local_port
      hot=button([:point,p.key],u-16,v-16,32,32)
      col=selected ? GOLD : (stage==:signal ? 0xffc188 : hue)
      z=MENU+(selected ? 28 : 8)
      if stage==:lost
        tint=p.unlock ? 0xffecd0 : 0xb4c7ed
        mark(:disc,u,v,24,24,INK,z,181) if selected || hot
        mark(:spark,u,v,30,30,INK,z+1,212)
        mark(:spark,u,v,23,24,tint,z+2,203+50*Math.sin(@clock*1.4+p.x))
      else
        mark(:glow,u,v,77,77,col,z,174,0,true)
        mark(:disc,u,v,31,31,INK,z+1)
        mark(:ring,u,v,29,29,col,z+2,209)
        mark(here ? :arrow : (stage==:signal ? :spark : :gem),u,v,19,19,col,z+3,255,here ? 90 : 0)
      end
      if selected || hot
        mark(:ring,u,v,45,45,GOLD,z+4)
        size=44+28*((@clock*0.65)%1)
        mark(:ring,u,v,size,size,GOLD,z+4,181*(72-size)/28)
      end
      return unless selected || hot || [:open,:visited].include?(stage) || (stage==:signal && (!m.earth? || m.scale>=1.4))
      title=stage==:lost ? (m.earth? ? '云下的灯' : '未知神域') : p.name.split(' · ').last
      w=34+18*title.length;u=u.clamp(w/2+4,W-w/2-4)
      y=v+(v<653 ? 29 : -64)
      button([:point,p.key],u-w/2,y,w,35)
      panel(u-w/2,y,w,35,selected ? GOLD : NIGHT,col,z+5,240,11)
      label(u,y+18,title,19,selected ? INK : WHITE,:center,z+6,true)
    end
    def world_chip(key,x,y,w,t,label_color=WHITE,lit=false)
      hot=button(key,x,y,w,42)
      panel(x,y,w,42,lit ? GOLD : GLASS,hot ? WHITE : (lit ? GOLD : EDGE),MENU+72,249,12)
      label(x+w/2,y+21,t,18,lit ? NIGHT : label_color,:center,MENU+73,true)
    end
    def planet_legend(m,c)
      z=MENU+70
      p=m.port; state=@g.visibility(p)
      is_here=(p.key==@g.local_port)
      n=@scene.shade_token.count { |_,k| k!=:lost }
      # Block click-through into offscreen landmarks.
      button(:rail,0,0,W,79);button(:rail,0,719,W,145)
      box(0,0,W,79,NIGHT,z)
      mark(:compass,53,40,52,52,c,z+1)
      label(98,39,m.earth? ? '人间航图' : '神域星图',33,WHITE,:left,z+1,true)
      label(275,41,"已知   #{n} / #{m.list.length}",19,c,:left,z+1,true)
      world_chip(:flip_layer,426,19,164,m.earth? ? 'T    神域星图' : 'T    人间航图',c)
      world_chip(:basin,602,19,155,'B    重生市图')
      world_chip(:home_marker,770,19,144,'R    我在哪')
      label(1013,40,format('× %.1f',m.scale),24,GOLD,:right,z+1,true)
      world_chip(:zoom_out,1037,19,60,'－')
      world_chip(:zoom_in,1104,19,60,'＋')
      world_chip(:back,1274,19,134,'Esc    返回')
      box(0,77,W,2,EDGE,z+1)
      box(0,719,W,145,NIGHT,z)
      box(0,719,W,2,EDGE,z+1)
      name=state==:lost ? (m.earth? ? '云下的灯' : '未知神域') : p.name
      status=is_here ? '你在这里' : {lost:'未知',signal:'收到线索',visited:'已到访',open:'可以启程'}[state]
      km=p.km(City::PORTS[@g.local_port])
      note=km && km>0 && state!=:lost ? "      相距约 #{km} km" : ''
      label(38,754,status+note,18,c,:left,z+2,true)
      label(35,798,name,name.length>12 ? 24 : 27,WHITE,:left,z+2,true)
      box(396,748,1,63,EDGE,z+1)
      info=if state==:lost
             p.hint || (m.earth? ? '云底有一点光。还没有信件能送到那里。' : '连神殿的名字也沉在星雾里。')
           elsif p.key==:homeport && @g.done?(:supper)
             '林舟回家了。许宁在南音馆等你看下一封回信。'
           else
             p.news
           end
      rows(info,31).first(2).each_with_index { |r,i| label(432,757+i*35,r,20,WHITE,:left,z+2) }
      act=@g.port_action(p)
      if act
        world_chip(:cross,1124,736,272,'F     '+act,GOLD,true)
      elsif !is_here
        reason=if [:open,:visited].include?(state)
                 '交战、护送时不能远行'
               elsif p.hint && state==:lost
                 '完成线索可揭雾'
               else
                 '后续篇章  ·  尚未开放'
               end
        label(1260,759,reason,19,MUTE,:center,z+1)
      end
      if p.scene && state==:visited
        world_chip(:detail,1124,act ? 787 : 781,272,'Tab     查看当地地图',c,is_here)
      end
      label(37,839,'点击或方向键选地点     ·     回车 / 滚轮缩放     ·     拖动 / WASD 平移     ·     金色为选中，箭头为你的位置',16,MUTE,:left,z+1)
      label(1401,843,m.earth? ? '地形 GEBCO 2025    /    游戏用图' : '神域之间的距离没有固定尺度',14,EDGE,:right,z+1)
    end
  end
end
