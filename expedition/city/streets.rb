module Azure
  class Canvas
    BUILDINGS=[
      [4,5,412,403],[428,6,398,399],[838,7,412,397],
      [8,417,400,388],[419,418,414,389],[840,416,411,391],
      [6,824,406,413],[421,839,409,400],[837,821,415,416]
    ]
    UTILITIES=[
      [5,117,303,162],[351,16,249,269],[648,53,275,237],[959,9,295,277],
      [83,325,160,284],[401,318,145,289],[642,325,273,283],[944,416,313,151],
      [10,636,296,256],[322,653,303,235],[641,693,289,179],[972,664,265,208],
      [11,916,293,313],[328,933,292,281],[650,1008,268,180],[949,913,304,303]
    ]
    SIZES=[6.3,3.5,3.5,2.15,1.65,1.54,2.05,3.7,2.45,2.21,1.87,1.82,2.71,3.66,1.9,3.38]
    WINDOWS=[0x57939a,0x544796,0xe39d76,0x349078,0xe2bdd9,0xb1bee6,0x164277]
    CITY_ART='Expedition/city/art/'
    def streets
      city_population
      @g.world.each_prop(@g.view_x,@g.view_y,W*0.5/@cell+7) { |p| city_prop(*p) }
      draw_people
      if @g.ally
        creature(@g.ally)
        mark(:gem,sx(@g.ally.x),sy(@g.ally.y)-89*@g.zoom,15,15,AQUA,44990)
      end
      warning(@g.surge) if @g.surge
      case @g.step
      when :park
        pulse_sprite(sx(164.3),sy(77.6),depth(77.6)) unless @g.battle_key
      when :uplink
        walker('pkmn_tangrowth',0,0,sx(162.1),sy(78.5),1.97*@g.zoom,depth(78.5))
      when :volt
        if @g.pet.id!='pikachu' && @scene.mode==:dialogue
          walker('pkmn_pikachu',1,0,sx(35),sy(54.7),1.78*@g.zoom,depth(54.7))
        end
      end
      waiting_room if @g.done?(:home)
      dock_rescue if @g.step==:quay || @g.step==:radio
      if @scene.mode==:play
        guide_trail unless @g.battle? || @g.free?
        pad_lights if City::PADS[@g.step]
      end
    end

    def pulse_sprite(x,y,z)
      return unless visible?(x,y,@cell*4)
      b=file('Graphics/Battlers/tangrowth_1')
      h=@cell*(2.75+0.05*Math.sin(@clock*4.7))
      mark(:glow,x,y-h*0.4,h*1.6,h*1.6,0xc464fc,z-2,107,0,true)
      put(b,x,y-0.47*h,h*b.width/b.height,h,z)
    end

    # Leave a physical trace of the ending where the family settled.
    def waiting_room
      open=@g.record['broadcast']==0
      a,b=open ? [96,27] : [77,170]
      return unless visible?(sx(a),sy(b),@cell*3)
      y=sy(b)-@cell*(open ? 2.88 : 1.77)
      z=depth(b)+4
      panel(sx(a)-100,y,200,52,NIGHT,open ? GOLD : AQUA,z)
      mark(:ring,sx(a)-66,y+26,30,32,open ? GOLD : AQUA,z+1)
      label(sx(a)+20,y+26,open ? '零号候车室' : '夜间候车室',22,WHITE,:center,z+2,true)
      [[-4,2],[4,2],[-4,5]].each_with_index do |(dx,dy),i|
        x,v=@g.world.nearest(a+dx,b+dy)
        next if @g.hero.at(x,v)<1.6
        citizen(x,v,[34,56,120][i],i%3,0)
      end
    end

    def city_prop(x,y,i,span,variant)
      return if (i==17 || (i==20 && x<45)) && @g.world.open?(x,y)
      u,v=sx(x),sy(y)+0.43*@cell
      large=i<9
      rect=large ? BUILDINGS[i] : UTILITIES[i-9]
      w=@cell*(large ? span+0.5 : [span+0.12,SIZES[i-9]].max)
      h=w*rect[3]/rect[2]
      h*=variant==0 ? 0.74 : 0.88+variant%4*0.12 if large
      return if v< -@cell || u+w/2< -@cell || u-w/2>W+@cell || v-h>H+@cell
      cover=@actors.any? do |a|
        a.y<y && (a.x-x).abs*@cell<w*0.47+10 && (y-a.y+0.28)*@cell<h
      end
      z=depth(y)
      mark(:glow,u,v-15,w*1.51,w*0.45,0x010914,300,208)
      b=file(CITY_ART+(large ? 'citybuild' : 'cityprop'))
      s=put(b,u,v-h/2,w,h,z,rect,nil,cover ? 65 : 255)
      if variant>0
        tint=WINDOWS[(variant-1)%WINDOWS.size]
        s.color.set(tint>>16,(tint>>8)&255,tint&255,45)
      end
      return if cover
      return if i==13 && ((y>160 && x>51 && !@g.done?(:shelter) && @g.step!=:shelter) ||
                            (x==120 && y==127 && !@g.done?(:light_done)))
      if [0,1,2,3,5,6,8,9,10,11,12,13,14,15,22,24].include?(i)
        light=[1,12,15,22].include?(i) ? 0x4cd5ff : i==24 ? 0xcd61f9 : 0xffa657
        light=RED if i==14 && !@g.morning?
        return if i==24 && @g.done?(y<160 ? :uplink : :last)
        a=large ? 66 : 102
        r=large ? w*0.44 : @cell*3.87
        yy=v-(i==13 || i==12 ? h*0.74 : large ? h*0.18 : h*0.51)
        mark(:glow,u,yy,r,r,light,z+2,a*0.67,0,true)
        mark(:glow,u,v+22,r*1.2,r*0.68,light,312,a,0,true)
        # Damp road reflects the windows as short, irregular ribbons.
        mark(:glow,u,v+56,r*0.31,r*0.76,light,313,53,0,true)
      end
      if i==9 && y==78 && !@g.done?(:volt)
        dx=u+0.42*w;dy=v-0.25*h
        mark(:glow,dx,dy,142,153,0xff5a13,z+3,198,0,true)
        9.times do |n|
          age=(@clock*(0.42+0.14*(n%4))+n*0.51)%1
          k=dx+Math.sin(n*7)*19+age*30
          mark(:glow,k,dy-160*age-35,55+age*120,83,0x1c1325,z+4,102*(1-age))
          mark(:spark,k,dy-115*age,12,20,GOLD,z+6,230*(1-age))
        end
      end
    end

    CHATTER=[
      ["都退后点，留条路给救护车！","有人丢了鞋，在铁栏杆上。","帮我找找，白色的喵喵。"],
      ["大厅的名单每小时更新一次。","有人把备用的空白纸全捐了。","让我坐会儿，我来替夜班。"],
      ["道馆里有地方过夜。","今天没有人来收旧电池。","那厂里的汽笛今晚没响。"],
      ["还以为下雨，原来是水管裂了。","能闻到新鲜泥土的味道。","先走南边的路吧。"],
      ["今晚的渡轮还开吗？","别用手去碰湖水。","我还记得这湖能钓鱼的时候。"],
      ["小测延期！我头一回高兴不起来。","图书馆通宵开放。","我拿到了老师签过名的地图。"],
      ["花坛下面全是隔夜的车票。","工人最近都在这儿等车。","我给他们留了把伞。"],
      ["摊位费涨了，还是没电。","面饼分半份也卖。","再熬一晚。"]
    ]
    def city_population
      @residents ||= begin
        rows=[]
        rnd=Random.new(6)
        11.step(185,11) do |x|
          15.step(145,13) do |y|
            dx=x+rnd.rand(-3..3);dy=y+rnd.rand(-4..4)
            next unless [-1,0,1].all? { |s| @g.world.walk?(dx+s,dy) }
            next if City::POINT.values.any? { |u,v| Math.hypot(dx-u,dy-v)<4 }
            sheet=[6,19,28,34,35,44,50,56,120,130][rnd.rand(10)]
            rows<<[dx,dy,sheet,rnd.rand(3)]
          end
        end
        rows
      end
      @people=[]
      @g.targets.each do |key|
        x,y=@g.location(key)
        next unless visible?(sx(x),sy(y),@cell*4.2)
        a=City::BEATS[key][2]
        if key==:breaker
          @people << [x+1.58,y-0.12,a,key]
        elsif key!=:relay
          @people << [x,y-0.18,a,key]
        end
        next unless key==@g.step
        (City::COCAST[key] || []).each_with_index do |other,j|
          dx,dy=[[1.7,-0.44],[-1.68,-0.35],[3.43,-0.53]][j]
          dx=-3.51 if key==:park && j==2
          u,v=@g.world.nearest(x+dx,y+dy)
          @people<<[u,v,other,nil]
        end
      end
      if @g.escort
        a=@g.escort
        @people<<[a.x,a.y,:luo,nil]
      end
      @actors<<@g.ally if @g.ally
    end
    def citizen(x,y,idx,dir,frame)
      u,v=sx(x),sy(y)
      mark(:disc,u,v,49*@g.zoom,16*@g.zoom,0x051926,941,130)
      walker(format("trchar%03d",idx),dir,frame,u,v,1.68*@g.zoom,depth(y)+2)
    end
    def draw_people
      @residents.each do |u,v,idx,n|
        next if !visible?(sx(u),sy(v),110) || (@g.battle? && @g.hero.at(u,v)<5)
        t=@clock*0.52+u+v
        x=u+0.9*Math.sin(t)
        moving=n!=2
        citizen(moving ? x : u,v,idx,moving ? (Math.cos(t)>0 ? 2 : 1) : 0,moving ? (@clock*3).to_i%4 : 0)
        if @g.hero.at(x,v)<2.5 && @scene.mode==:play && !@g.battle?
          line=@g.morning? ? ['回去睡一觉，醒来接着修。','先抬木板，你抬那头。','失物招领搬到广场啦。'][n] : CHATTER[@g.world.zone(u,v)][n]
          label(sx(u),sy(v)-90,line,16,WHITE,:center,45002,false,true)
        end
      end
      @people.each do |x,y,a,key|
        n=City::CAST.fetch(a)
        important=key && (@g.current==key || @g.step==key)
        if n[1]
          d=@g.hero.at(x,y)
          dx=@g.hero.x-x;dy=@g.hero.y-y
          face=dx.abs>dy.abs ? (dx<0 ? 1 : 2) : (dy<0 ? 3 : 0)
          frame=0
          if @g.escort && a==:luo
            frame=(@g.escort.walk*2.7).to_i%4
            face=@g.escort.dir
          end
          # Give duels room, including when a supporting trainer is present.
          if @g.battle_key && key==@g.step
            y-=1.04
          elsif @g.battle_key && !key
            next
          end
          citizen(x,y,n[1],d<3.5 ? face : 0,frame)
        end
        next unless @scene.mode==:play && !@g.battle? && key
        tint=important ? GOLD : (City::BEATS[key][0]==8 ? AQUA : WHITE)
        yy=sy(y)-90*@g.zoom
        mark(:gem,sx(x),yy-23+3*Math.sin(@clock*3),20,20,tint,44996) if important || tint==AQUA
        label(sx(x),yy,n[0],18,tint,:center,44998,true,true) if important || @g.hero.at(x,y)<5
      end
    end

    def dock_rescue
      t=if @g.step==:radio
          1
        elsif @scene.mode==:dialogue && @scene.script_id==:quay && @scene.page>=5
          @scene.page>5 ? 1 : [1,(@clock-@scene.changed_at)*1.1].min
        else
          0
        end
      x,y=154-t*1.34,136.0-t*4.19
      mark(:disc,sx(x),sy(y),68,30,0x967049,510)
      walker("pkmn_popplio",2,0,sx(x),sy(y)-3+2*Math.sin(@clock*3),1.72,depth(y)+5)
      walker("pkmn_grimer",1,0,sx(x)-57,sy(y)+14,1.53,depth(y)+20) if @scene.mode==:dialogue && @scene.page>=3
    end
    def guide_trail
      goal=@g.waypoint
      @g.world.trail(@g.hero,goal,16).each_with_index do |(x,y),i|
        glow=1-((@clock*1.25-i*0.13)%1)
        mark(:gem,sx(x),sy(y),15,12,GOLD,650,145+110*glow)
      end
      mark(:ring,sx(goal[0]),sy(goal[1]),80,46,GOLD,652,243)
    end
    def pad_lights
      City::PADS[@g.step].each_with_index do |(x,y),i|
        c=i==0 ? AQUA : GOLD
        mark(:field,sx(x),sy(y),2*@cell,2*@cell,c,850)
        mark(:ring,sx(x),sy(y),1.78*@cell,1.78*@cell,c,851)
        label(sx(x),sy(y)+@cell*1.05,i==0 ? '伙伴' : '训练家',17,c,:center,43001,true,true)
      end
    end
    def city_weather
      return if @g.zone==8
      if @g.morning?
        mark(:glow,230,51,1920,1200,0xffce8b,53001,41,0,true)
        return
      end
      59.times do |i|
        u=(i*431.73-@clock*(168+i)-@g.view_x*@cell)%W
        v=(i*733.54+@clock*(590+i*8)-@g.view_y*@cell)%H
        mark(:streak,u,v,12+i%17,7,0xcae8ff,53001,86,-105)
        next unless i%5==0
        p=(@clock*1.4+i*0.82)%1
        mark(:ring,(i*227-@g.view_x*@cell)%W,(i*189-@g.view_y*@cell)%H,54*p,22*p,0xb1efff,305,175*(1-p))
      end
    end
  end
end
