module Azure
  class Scene
    attr_reader :local_chart
    def open_atlas(local)
      @local_chart=local
      menu(:map,local ? game.zone : (game.abroad? ? 4 : City.outer(game.zone)))
    end
    def focus_room
      @index=game.zone if City.outer(game.zone)==index
      @local_chart=true
    end
    # Directional browsing on the drawing, instead of a numerical list.
    def neighbour(dx,dy)
      x,y=City::REGION.fetch(index)
      keys=City::REGION.keys.reject { |i| i==index }
      best=keys.min_by do |k|
        u,v=City::REGION[k]
        d=(u-x)*dx+(v-y)*dy
        d<=0 ? 10000 : Math.hypot(u-x,v-y)+3*((u-x)*dy-(v-y)*dx).abs
      end
      u,v=City::REGION[best]
      @index=best if (u-x)*dx+(v-y)*dy>0
    end
    def atlas_input(back,enter,dx,dy)
      return open_world if tap(:M) || @click==:world
      return resume if back || (tap(:B) && !local_chart) || (tap(:X) && local_chart)
      if tap(:TAB) || tap(:B) || tap(:X) || @click==:atlas_toggle
        return open_world if [17,18].include?(index)
        if local_chart
          @index=City.outer(index);@local_chart=false
        else
          focus_room
        end
        return
      end
      action,n=@click
      if local_chart
        rooms=[City.outer(index)]+City::OUTER.keys.select { |z| City.outer(z)==City.outer(index) && game.beacons.include?(z) }
        @index=rooms[(rooms.index(index).to_i+dx+dy)%rooms.size] if dx!=0 || dy!=0
        if @click==:ground && game.beacons.include?(index)
          cell=City.position(index,(mouse[0]-36)*720/1020.0,(mouse[1]-112)*480/680.0)
          dest=game.world.nearest(*cell)
          if dest && City.area(*dest)==index
            game.mark_destination(index,dest.map(&:round))
            return resume
          end
        end
        if action==:spot
          game.mark_destination(index,n)
          return resume
        end
      else
        neighbour(dx,dy) if dx!=0 || dy!=0
        if action==:place
          return focus_room if index==n
          @index=n
        end
      end
      if tap(:R) || @click==:clear
        game.clear_marker
        resume
      elsif enter || @click==:pin
        game.mark_destination(index)
        resume
      elsif (tap(:F) || @click==:travel) && game.travel(City.outer(index))
        resume
      end
    end
  end

  class Canvas
    # Keep the walking view clear. Full controls expand when enemies engage.
    def exploration_hud
      x=24;y=24
      panel(x,y,390,105,INK,EDGE,UI,235,9)
      label(x+16,y+28,@g.objective_text,20,PAPER,:left,UI+5,true)
      button(:journal,x,y,390,47)
      ids=([@g.pet.id]+@g.bag.keys).uniq.first(6)
      6.times do |i|
        u=x+34+i*55
        mark(:disc,u,y+75,39,39,0x344751,UI+2)
        icon(ids[i],u,y+74,46,UI+3) if ids[i]
      end
      button(:party,x,y+48,390,57)
      x=W-218;w=194;h=114
      panel(x,y,w+2,h+34,INK,EDGE,UI,237,8)
      b=paper(@g.zone);put(b,x+w/2+1,y+h/2+3,w-6,h-4,UI+1)
      ox,oy=City.origin(@g.zone); mw,mh=City.size(@g.zone)
      pixel=lambda { |wx,wy| [x+4+(wx-ox)/mw.to_f*(w-6),y+5+(wy-oy)/mh.to_f*(h-4)] }
      if (g=@g.waypoint) && City.area(*g)==@g.zone
        px,py=pixel.call(*g);mark(:gem,px,py,12,12,GOLD,UI+5)
      end
      px,py=pixel.call(@g.hero.x,@g.hero.y)
      mark(:disc,px,py,11,11,INK,UI+6);mark(:disc,px,py,7,7,AQUA,UI+7)
      label(x+w/2,y+h+18,@g.region,16,PAPER,:center,UI+6,true)
      button(:map,x,y,w+2,h+34)
    end
    def city_tracker
      hx=sx(@g.hero.x);hy=sy(@g.hero.y)
      left=hy<307 && hx<384 ? 347 : 24
      x=left;y=24
      hot=button(:journal,x,y,298,103)
      panel(x,y,298,103,INK,hot ? WHITE : EDGE,UI,240,16)
      col=@g.task==0 ? GOLD : AQUA
      head=@g.task==0 ? (@g.done?(:home) ? '卷一完' : @g.chapter) : '街坊委托'
      mark(:gem,x+25,y+30,15,16,col,UI+6)
      head=@g.tide_header if @g.abroad?
      label(x+44,y+30,head,18,col,:left,UI+6,true)
      label(x+280,y+30,'N  案件簿',16,MUTE,:right)
      label(x+19,y+71,@g.objective_text,20,WHITE,:left,UI+6,true)
      if @g.second_voice? && @g.hero.at(*City::POINT[:sun])<7
        panel(W/2-244,26,488,76,NIGHT,EDGE)
        label(W/2,55,'林舟踩金环，按 F 让伙伴守青环',20,WHITE,:center)
        bar(W/2-211,82,422,6,@g.patience.to_f/1.3,AQUA)
      elsif City::PADS[@g.step] && @g.hero.at(*@g.location(@g.step))<6 && !@g.battle?
        panel(W/2-266,26,532,76,NIGHT,EDGE)
        label(W/2,55,'右键指挥伙伴踩青色圆环，自己站在金色圆环内',20,WHITE,:center)
        bar(W/2-235,82,470,6,@g.charge,AQUA)
      elsif @g.step==:wreck && @g.zone==0 && @g.task==0 && !@g.battle? && @g.time<22 && hy>=270
        panel(W/2-244,26,488,47,NIGHT,EDGE)
        label(W/2,50,'左键或 WASD 移动     ·     F 交谈与过门',20,WHITE,:center)
      end
      x=hy<268 && hx>W-360 ? W-602 : W-292
      panel(x,y,268,103,INK,button(:map,x,y,268,103) ? WHITE : EDGE,UI,240)
      mark(:compass,x+50,y+51,66,66,@g.guided ? GOLD : AQUA,UI+2,219)
      label(x+93,y+32,@g.region,22,WHITE,:left,UI+4,true)
      label(x+94,y+70,'M 世界    X 街区',18,MUTE)
      button(:streetmap,x+174,y+46,94,56)
      if (place=@scene.new_port)
        panel(x,133,268,40,INK,GOLD,UI,242,13)
        label(x+134,153,'雾散了   ·   '+place.name.split(' · ').last,17,GOLD,:center,UI+3,true)
        button([:reach,place.key],x,133,268,40)
      end
      unless @g.battle? || @g.free?
        a=@g.hero
        goal=@g.waypoint
        region=City::DISTRICTS[@g.world.zone(*@g.destination)]
        txt=@g.portal? ? region : "本区  ·  #{a.at(*goal).round} 格"
        panel(left,133,298,40,INK,EDGE,UI,236,12)
        mark(:arrow,left+25,153,25,24,col,UI+5,255,degrees(goal[0]-a.x,goal[1]-a.y))
        label(left+49,153,txt,17,WHITE,:left,UI+4)
        label(left+281,153,@g.guided ? 'H  收起' : 'H  指路',17,GOLD,:right)
        button(:guide,left,133,298,40)
      end
      unless @g.battle?
        t=@g.endings.key?('call') ? '旅人列传' : '站台来电'
        pill(left,179,140,'C',t,:shelf,GOLD)
      end
      p=@g.pet
      x=@g.battle? ? left : (hy>H-118 && hx<380 ? 347 : 24)
      y=@g.battle? ? 137 : H-106
      panel(x,y,298,82,INK,button(:party,x,y,298,82) ? WHITE : EDGE,UI,241)
      icon(p.id,x+44,y+33,79,UI+4)
      label(x+83,y+21,"#{p.name}    Lv.#{@g.training_level(p.id)}",17,WHITE,:left,UI+5,true)
      tag(x+274,y+22,'P',UI+6,GOLD,26)
      bar(x+83,y+42,147,8,p.hp.to_f/p.max,p.hp<p.max*0.4 ? RED : AQUA)
      label(x+244,y+45,p.hp,15,AQUA)
      mark(:trainer,x+64,y+63,16,16,GOLD,UI+6)
      bar(x+83,y+60,147,7,@g.hero.hp.to_f/@g.hero.max,@g.hero.hp<48 ? RED : GOLD)
      label(x+244,y+63,@g.hero.hp,15,GOLD)
    end
    def city_bar
      # Minimal walking controls. Attacks, throw, healing and UI still work.
      x=sy(@g.hero.y)>H-82 && sx(@g.hero.x)>W-485 ? W-900 : W-431
      y=H-74
      panel(x,y,407,50,INK,EDGE,UI,239)
      label(x+22,y+25,'J K L  招式',18,WHITE)
      button(0,x,y,115,50)
      label(x+136,y+25,'Q 伤药',18,WHITE);button(:heal,x+126,y,77,50)
      label(x+223,y+25,'E 投球',18,WHITE);button(:throw,x+211,y,78,50)
      label(x+307,y+25,'Esc 指南',18,GOLD);button(:pause,x+295,y,109,50)
    end
    GEM_TONES=[0xffc36a,0x95e3f7,0xffad79,0xd7b3fe,0x82deed,0xcdbaff,0x80cae8,0xffb087,0x9cddd8,0x9ce49e,0x98dffd]
    GEM_TONES[16]=0xc9eaff
    GEM_TONES[17]=0xffbb80
    GEM_TONES[18]=0xe1c7ff
    TAGLINES=[
      '从车站北上通往货场，南面的老街藏着电系道馆和一处废渡口。',
      '跨过石桥登上长阶，就是联盟大厅。诊疗站在西岸凉亭。',
      '铁桥将工厂和仓库连在一起。货场西北有条进森林的路。',
      '温室东侧的小径向北通往栖雾森林。走进高草时，留心脚边的声音。',
      '灯塔守着东岬。去潮汐岛的船从西侧码头出发。',
      '山腰是学校，往东有座小天文台。天晴时能从那边上风脊。',
      '过运河有好几条路。自行车行的老板也收旧车铃。',
      '西码头一入夜便飘出饭香。停电的那片街在东边。',
      '轨道两侧的检修道交错而行。瀑布把整个月台照得透亮。',
      '水渠底下有只白色的宝可梦。森林腹地还立着一道古老的门。',
      '村民沿旧铁路绕岛一周。岛西的洞口总能听见歌声。'
    ]
    TAGLINES[16]='向西北走，上断风岭。林中藏着穿山的旧道。'
    TAGLINES[29]='杉木桥以北的草丛有野生宝可梦。西北山洞与东北山道都能到断风岭。'
    TAGLINES[30]='沿石阶爬上山梁。东面通风脊营地，山腰洞口能绕回栖雾森林。'
    TAGLINES[31]='水晶湖的两边各有一个出口。西南回森林，东北上山。'
    def city_map
      local=@scene.local_chart
      idx=@scene.index
      here=City.outer(idx)
      z=MENU
      box(0,0,W,H,NIGHT,z+1)
      title=local ? City::DISTRICTS[idx] : '重生市与湖湾'
      mark(:compass,68,59,49,49,GOLD,z+3)
      label(118,59,title,34,WHITE,:left,z+4,true)
      label(412,61,local ? '街区详图' : '地 区 总 图',18,GOLD,:left,z+4)
      finds=City::SITES.keys.count { |k| @g.inspected?(k) }
      label(715,57,"探访   #{@g.beacons.length} / #{City::LOC.compact.size}     ·     发现   #{finds} / #{City::SITES.size}",19,WHITE,:center,z+4)
      pill_map(:world,915,34,137,'M   世界')
      pill_map(:atlas_toggle,1062,34,210,local ? ([17,18].include?(idx) ? 'Tab  世界' : 'Tab  地区总图') : 'Tab  街区详图')
      pill_map(:back,1283,34,120,'Esc 返回')
      box(26,92,W-52,1,EDGE,z+3)
      box(33,109,1026,686,GOLD,z+2)
      put(paper(local ? idx : :region),546,452,1020,680,z+3)
      if local
        local_art(idx)
      else
        regional_art(idx)
      end
      x=1085
      col=GEM_TONES[here]
      ok=@g.beacons.include?(idx)
      label(x,136,ok ? '已到访' : '尚未到访',18,col,:left,z+5,true)
      label(x,184,City::DISTRICTS[idx],32,WHITE,:left,z+5,true)
      if local
        chart_list(idx)
      else
        total=City::SITES.keys.select { |k| City.outer(City.area(*City::POINT[k]))==idx }
        n=total.count { |k| @g.inspected?(k) }
        label(x,228,"#{City::STOPS[idx]}   /   发现  #{n} / #{total.size}",18,col,:left,z+5,true)
        rows(TAGLINES[idx],15).each_with_index { |row,k| label(x,283+k*32,row,20,WHITE,:left,z+5) }
        box(x,391,314,1,EDGE,z+4)
        label(x,428,'相邻区域',19,GOLD,:left,z+5,true)
        exits=@g.routes(idx).keys.select { |k| City::REGION.key?(k) && !@g.barrier(idx,k) }
        exits.each_with_index do |k,i|
          xx=x+i%2*160; yy=458+i/2*44
          active=button([:place,k],xx,yy,148,38)
          panel(xx,yy,148,38,GLASS,active ? GOLD : EDGE,z+3,246,9)
          label(xx+74,yy+19,City::DISTRICTS[k],17,WHITE,:center,z+5)
        end
      end
      if @g.pin
        pill_map(:clear,x,597,314,'R  取消标记，回到任务')
      else
        dest=City::DISTRICTS[@g.world.zone(*@g.destination)]
        label(x,617,@g.free? ? '自由探索' : "当前目标    #{dest}",18,GOLD,:left,z+5)
      end
      choice(:pin,x,660,314,55,'回车    指路到此',false)
      if [17,18].include?(idx)
        pill_map(:world,x,739,314,'M    通过世界地图远行')
      elsif @g.can_travel?(here)
        choice(:travel,x,728,314,64,"F    前往#{City::STOPS[here]}",true)
      else
        msg=@g.step==:quay ? '护送居民时需步行。' : (@g.battle? ? '交战中无法旅行。' : '到访后可在此快速旅行。')
        label(x,761,msg,18,MUTE,:left,z+5)
      end
      txt=local ? '明亮部分为走过的地方    ·    点击街道设标记    ·    ← → 切换本区楼层' : '方向键或点击选区    ·    再点一次看街区    ·    金色菱形为任务，青色为你的位置'
      label(38,829,txt,18,MUTE,:left,z+5)
    end
    def pill_map(action,x,y,w,text)
      panel(x,y,w,45,GLASS,button(action,x,y,w,45) ? GOLD : EDGE,MENU+3,251,12)
      label(x+w/2,y+23,text,18,WHITE,:center,MENU+4,true)
    end
    def chart_name(u,v,title,col,accent=false,action=nil)
      width=title.size*18+28
      u=u.clamp(38+width/2,1054-width/2)
      v=v.clamp(132,772)
      z=MENU+16
      hot=action && button(action,u-width/2,v-18,width,37)
      panel(u-width/2,v-18,width,36,accent ? col : NIGHT,hot ? WHITE : col,z,accent ? 253 : 231,11)
      label(u,v,title,18,accent ? INK : WHITE,:center,z+2,accent)
    end
    def compass_pin(u,v,col,player=false)
      z=MENU+13
      mark(:disc,u,v,30,30,NIGHT,z,236)
      mark(player ? :arrow : :gem,u,v,24,24,col,z+1,255,player ? degrees(*@g.hero.forward) : 0)
      w=41+5*Math.sin(@clock*4)
      mark(:ring,u,v,w,w,col,z+1,227)
    end
    def regional_art(idx)
      z=MENU
      box(36,112,1020,680,0x142040,z+4,39)
      project=lambda { |k| a,b=City::REGION[k]; [36+a*17/12,112+b*17/12] }
      x,y=project.call(idx)
      @g.routes(idx).each_key do |dest|
        next if !City::REGION.key?(dest) || @g.barrier(idx,dest)
        u,v=project.call(dest)
        n=(Math.hypot(u-x,v-y)/12).ceil
        n.times do |i|
          t=i.to_f/n
          px=x+(u-x)*t
          py=y+(v-y)*t-20*Math.sin(t*Math::PI)
          mark(:disc,px,py,10,10,NIGHT,z+5,142)
          mark(:disc,px,py,6,6,GOLD,z+6,234)
        end
      end
      player=City.outer(@g.zone)
      goal=City.outer(@g.world.zone(*@g.destination)) unless @g.free?
      City::REGION.each_key do |k|
        u,v=project.call(k)
        hot=button([:place,k],u-65,v-44,130,101)
        col=k==idx ? GOLD : (k==player ? AQUA : GEM_TONES[k])
        if k==goal && k==player
          compass_pin(u-21,v,GOLD)
          compass_pin(u+21,v,AQUA,true)
        elsif k==goal || k==player
          compass_pin(u,v,k==player ? AQUA : GOLD,k==player)
        else
          mark(:disc,u,v,25,25,INK,z+11)
          mark(@g.beacons.include?(k) ? :disc : :ring,u,v,14,14,col,z+13)
        end
        chart_name(u,v+39,City::DISTRICTS[k],hot ? WHITE : col,k==idx,[:place,k])
      end
    end
    def chart_list(idx)
      x=1085;z=MENU+6
      sites=@g.sites(idx)
      n=sites.count { |id| @g.inspected?(id) }
      label(x,234,"沿途发现    #{n} / #{sites.size}",20,GOLD,:left,z,true)
      sites.each_with_index do |id,i|
        found=@g.inspected?(id)
        known=found || @g.seen?(idx,City::POINT[id])
        text=known ? City::SITES[id][0] : '尚未发现'
        y=274+i*41
        hot=known && button([:spot,City::POINT[id]],x,y-20,311,39)
        col=hot ? GOLD : (known ? WHITE : MUTE)
        mark(found ? :gem : :ring,x+11,y,15,15,found ? AQUA : GOLD,z)
        label(x+34,y,text,19,col,:left,z)
      end
      box(x,403,314,1,EDGE,z)
      label(x,445,'调查过的地点可点击指路',17,MUTE,:left,z)
      if City::WILDS.key?(idx)
        label(x,495,'山林手记',20,GOLD,:left,z,true)
        rows(TAGLINES.fetch(idx),16).each_with_index { |text,i| label(x,530+i*24,text,17,WHITE,:left,z) }
        return
      elsif [17,18].include?(idx)
        label(x,495,'间章   ·   门外的人',20,GOLD,:left,z,true)
        line=@g.tides ? City::BEATS[@g.tides][3] : '已完结。可回访神殿与南音馆。'
        label(x,551,line,18,WHITE,:left,z)
        return
      end
      label(x,495,"校时仪    #{@g.ready_keys} / 3",20,GOLD,:left,z,true)
      City::CLOCK_KEYS.each_with_index do |id,k|
        typ=City::ASPECTS[id];u=x+24+k*62
        col=@g.activated?(id) ? TYPES[typ][1] : EDGE
        mark(:ring,u,547,45,45,col,z)
        mark(typ,u,547,30,30,col,z+1)
      end
    end
    # The artist's streets are the local map. A low-resolution translucent
    # mask distinguishes unvisited lanes from walls and follows the saved walk.
    def fog(idx)
      token=[@g.object_id,idx,@g.mapped,@g.done?(:uplink)]
      return @haze if @fog_key==token
      @fog_key=token
      @haze.dispose if @haze
      w,h=City.size(idx)
      x,y=City.origin(idx)
      @haze=Bitmap.new(w*3,h*3)
      unknown=Color.new(11,32,58,166)
      street=Color.new(24,42,55,89)
      seen=Color.new(16,32,45,43)
      h.times do |b|
        w.times do |a|
          xy=[x+a,y+b]
          clear=@g.seen?(idx,xy)
          floor=@g.world.open?(*xy)
          next if clear && floor
          @haze.fill_rect(3*a,3*b,3,3,clear ? seen : (floor ? street : unknown))
        end
      end
      @haze
    end
    def local_art(idx)
      z=MENU
      put(fog(idx),546,452,1020,680,z+4)
      button(:ground,36,112,1020,680)
      a,b=City.origin(idx)
      w,h=City.size(idx)
      xy=lambda { |x,y| [36+(x-a)*1020/w,112+(y-b)*680/h] }
      if @g.zone==idx && @g.guided && !@g.free?
        @g.guide_route(@g.waypoint,250).each do |p|
          u,v=xy.call(*p)
          mark(:disc,u,v,7,7,GOLD,z+8)
        end
      end
      City::STREETS.fetch(idx,[]).each do |home|
        threshold=@g.door(home);pt=@g.world.nav_anchor(*threshold)
        next unless pt && (@g.visits.key?(home.id) || @g.seen?(idx,pt))
        u,v=xy.call(*threshold)
        state=@g.visits[home.id].to_i
        col=state>=2 ? AQUA : state==1 ? GOLD : WHITE
        mark(:disc,u,v,15,15,INK,z+8)
        box(u-3,v-4,6,8,col,z+9)
        if button([:spot,pt],u-10,v-10,20,20)
          chart_name(u,v<160 ? v+24 : v-24,home.title,col)
        end
      end
      @g.sites(idx).each do |k|
        pt=City::POINT[k]
        next unless @g.inspected?(k) || @g.seen?(idx,pt)
        u,v=xy.call(*pt)
        mark(:disc,u,v,27,27,INK,z+9)
        mark(:spark,u,v,24,24,@g.inspected?(k) ? AQUA : WHITE,z+10)
        chart_name(u,v-36,City::SITES[k][0],AQUA) if button([:spot,pt],u-16,v-16,32,32)
      end
      @g.routes(idx).each do |dest,pt|
        u,v=xy.call(*pt)
        col=@g.barrier(idx,dest) ? EDGE : AQUA
        name=dest==15 && !@g.beacons.include?(15) ? '林中的门' : City::DISTRICTS[dest]
        name='塔下的门' if dest==18 && !@g.done?(:banyan)
        name='旧拱门' if dest==8
        sign=v<177 ? v+36 : v-36
        # Two western quay exits on the same shore: make room for both.
        sign=v+34 if idx==0 && dest==4
        mark(:ring,u,v,24,24,WHITE,z+11)
        chart_name(u,sign,name,col,false,[:spot,pt])
      end
      unless @g.free?
        target=(@g.zone==idx ? @g.waypoint : @g.destination)
        compass_pin(*xy.call(*target),GOLD) if @g.world.zone(*target)==idx
      end
      compass_pin(*xy.call(@g.hero.x,@g.hero.y),AQUA,true) if @g.zone==idx
    end
    def shell
      z=MENU
      panel(357,203,726,458,NIGHT,GOLD,z+2,252,20)
      heading(399,254,:water,'螺笛','潮汐岛   ·   西岸',638)
      prompt=if @scene.miss_until && @clock<@scene.miss_until
        '浪声盖住了笛声。再试一次。'
      else
        '吹四个音，等湖里的回应。'
      end
      label(W/2,331,prompt,24,WHITE,:center,z+6)
      tone=%w[低 中 高]
      4.times do |i|
        n=@g.notes[i]
        u=586+i*90
        mark(:ring,u,411,68,68,n ? AQUA : EDGE,z+4)
        label(u,411,tone[n],25,AQUA,:center,z+6,true) if n
      end
      %w[J K L].each_with_index do |key,i|
        pill_map([:note,i],472+i*170,492,154,"#{key}    #{tone[i]}音")
      end
      label(720,602,'按 Esc 收起螺笛    ·    守塔人住在珊瑚港东岬',18,MUTE,:center,z+6)
    end
  end
end
