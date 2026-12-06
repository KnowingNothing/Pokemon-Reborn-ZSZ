module Azure
  class Canvas
    NIGHT=0x101e2e
    GLASS=0x19364b
    def city_title
      b=file(CITY_ART+'cityvista')
      put(b,W*0.5,H/2,W,W.to_f*b.height/b.width,0)
      mark(:shade,505,H/2,1010,H,0x071427,3,238)
      x=96
      mark(:compass,x+21,108,52,52,GOLD,10)
      label(x+66,106,"宝 可 梦   ·   重 生",24,WHITE,:left,11,true)
      label(x-5,213,"零号站台",92,WHITE,:left,13,true)
      box(x,291,73,2,GOLD,10)
      label(x+92,290,"P L A T F O R M    Z E R O",19,GOLD,:left,11,true)
      label(x,358,'广播说，车站里已经没有人了。',25,WHITE,:left,10)
      label(x,398,'铁轨底下，却有人敲了三下。',25,WHITE,:left,10)
      choice(:city,x,464,427,70,@scene.started ? "继续主线    ·    重生市" : "登上夜车    ·    重生市主线",@scene.index==0)
      panel(x+443,474,140,50,INK,button(:city_slot,x+443,474,140,50) ? GOLD : EDGE,MENU+6)
      label(x+513,499,"◀   #{@scene.city_slot==:city ? 'A' : 'B'} 档   ▶",20,WHITE,:center,MENU+8)
      choice(:start,x,546,427,61,@scene.slots[:island][:started] ? "继续探险    ·    蔚蓝岛" : "自由探险    ·    蔚蓝岛",@scene.index==1)
      choice(:classic,x,619,427,61,"《重生》原剧情",@scene.index==2)
      txt=@scene.started ? "#{@g.chapter}    /    #{@g.region}" : "卷一    /    重生市篇    /    独立存档"
      label(x+2,729,txt,19,GOLD,:left,12)
      label(x+2,806,"↑ ↓  选择      ← →  切换城市存档      回车  确认      G  全屏      Esc  退出",18,MUTE,:left,12)
      mark(:disc,1117,762,92,26,INK,22,150)
      mark(:disc,1201,772,71,22,INK,22,150)
      walker(AVATARS[@g.avatar]+"_walk",3,0,1117,762,2.88,26)
      walker('pkmn_'+@g.pet.id,3,0,1201,772+Math.sin(@clock*2.8),2.25,27)
      @cell=45
      city_weather
    end

    def city_origin(id)
      return '联盟大厅' if SPECIES.keys.first(4).include?(id)
      mon=@g.wild.find { |w| w.id==id && !w.trial }
      mon ? City::DISTRICTS[@g.world.zone(*mon.home)] : '蔚蓝岛'
    end

    def city_tracker
      panel(24,170,315,96,NIGHT,button(:journal,24,170,315,96) ? GOLD : EDGE)
      c=(@g.task==0 ? GOLD : AQUA)
      head=@g.task==0 ? (@g.done?(:home) ? '卷一完' : @g.chapter) : "街坊委托"
      mark(:gem,50,197,18,18,c,UI+4)
      label(70,197,head,18,c,:left,UI+6,true)
      label(319,196,'N  案件簿',16,MUTE,:right)
      label(43,237,@g.objective_text,20,WHITE,:left,UI+6,true)
      if City::PADS[@g.step] && @g.hero.at(*@g.location(@g.step))<6 && !@g.battle?
        panel(W/2-266,26,532,76,NIGHT,EDGE)
        label(W/2,55,'右键指挥伙伴踩青色圆环，自己站在金色圆环内',20,WHITE,:center)
        bar(W/2-235,82,470,6,@g.charge,AQUA)
      elsif @g.step==:wreck && !@g.battle?
        panel(W/2-235,26,470,48,NIGHT,EDGE)
        label(W/2,50,'WASD 移动    ·    沿金色路标靠近后按 F',20,WHITE,:center)
      end
      x=W-275; y=24
      panel(x,y,251,185,NIGHT,button(:map,x,y,251,185) ? GOLD : EDGE)
      label(x+17,y+24,@g.region,20,WHITE,:left,UI+6,true)
      label(x+231,y+24,"M  地图",17,MUTE,:right)
      b=file('Expedition/streets/map')
      a=@g.hero
      cx=(a.x*3).round.clamp(62,b.width-62)
      cy=(a.y*3).round.clamp(27,b.height-27)
      u=x+125;v=y+96
      put(b,u,v,230,100,UI+2,[cx-62,cy-27,124,54])
      hx=u+(a.x*3-cx)*230/124
      hy=v+(a.y*3-cy)*100/54
      px,py=@g.waypoint
      make=lambda do |coords,col|
        l=hx+(coords[0]-a.x)*5.55;k=hy+(coords[1]-a.y)*5.55
        mark(:gem,l,k,10,10,col,UI+5) if (l-u).abs<109 && (k-v).abs<45
      end
      @g.near.each { |w| make.call([w.x,w.y],RED) unless w.down }
      make.call([px,py],GOLD) unless @g.free?
      mark(:disc,hx,hy,22,22,INK,UI+6)
      mark(:arrow,hx,hy,18,18,WHITE,UI+7,255,degrees(*a.forward))
      return label(x+126,y+166,'按 M 选择目的地',16,GOLD,:center) if @g.free?
      mark(:arrow,x+29,y+165,24,23,GOLD,UI+5,255,degrees(px-a.x,py-a.y))
      label(x+49,y+166,"#{City::DISTRICTS[@g.world.zone(px,py)]}   ·   #{a.at(px,py).round} 格",16,GOLD)
    end
    def cinematic(key)
      cut=[:train,:brake,:shelter,:account].include?(key)
      if cut || @scene.replay
        if cut
          b=file(CITY_ART+'arrival')
          row=[:train,:brake].include?(key) ? 0 : 629
          put(b,W/2+22*Math.sin(@clock*0.19),375,1608,802,1,[0,row,1254,624])
        else
          b=file(CITY_ART+'cityvista')
          put(b,W/2,H/2,W,W.to_f*b.height/b.width,1)
        end
        box(0,752,W,112,NIGHT,4)
      else
        landscape
      end
      box(0,0,W,70,NIGHT,UI,232)
      mark(:gem,57,35,22,22,GOLD,UI+2)
      chapter,spot,_,name=City::BEATS[key]
      label(85,35,City::CHAPTERS[chapter],22,GOLD,:left,UI+4,true)
      loc=[:train,:brake].include?(key) ? '驶往重生市' : City::DISTRICTS[@g.world.zone(*City::POINT[spot])]
      label(378,35,loc+'    /    '+name,19,MUTE,:left,UI+4)
      label(W-51,35,@scene.replay ? "回看   ·   Esc 返回案件簿" : "零号站台     /     卷一",18,WHITE,:right,UI+5)
    end

    def portrait(who)
      num=City::CAST[who][2]
      z=MENU+6
      if num
        src='Graphics/Transitions/vsTrainer'+num.to_s
        if File.exist?(src+'.png')
          # Original Reborn portrait strip, with varying transparent side gutters.
          shift={181=>-9,83=>12,84=>-13,44=>10,120=>12,15=>-16}.fetch(num,0)
          s=num==15 ? 1.21 : num==120 ? 1.53 : 1.79
          put(file(src),219+shift*s,789-58*s,256*s,128*s,z)
        else
          b=file(format("Graphics/Characters/trainer%03d",num))
          scale=195.0/b.height
          put(b,219,694,b.width*scale,195,z)
        end
      elsif who==:you
        walker(AVATARS[@g.avatar]+"_walk",0,0,220,777,4.15,z)
      else
        mark(:compass,219,688,135,135,GOLD,z,184)
        mark(:ring,219,688,172,172,WINDOWS[5],z-1,66)
      end
    end
    def rows(text,n)
      text.scan(/.{1,#{n}}[，。！？、」”……]?/)
    end
    def dialogue
      s=@scene
      key=s.script_id
      cinematic(key)
      who,text,_,_,cue=s.lines[s.page]
      clue(cue) unless s.choice_open
      name=City::CAST.fetch(who)[0]
      if s.choice_open
        box(0,70,W,H-70,0x071725,MENU,123)
        y=529-s.opts.length*79
        s.opts.each_with_index do |v,i|
          choice([:vote,i],809,y+i*79,546,68,v,i==s.index)
        end
      end
      panel(58,550,1324,265,NIGHT,0x8ca5a8,MENU+2,251,18)
      # A ticket stub with a distinct portrait on its left edge.
      panel(69,561,301,243,GLASS,GLASS,MENU+3,255,13)
      mark(:glow,219,685,298,246,0x43ac9d,MENU+4,88)
      portrait(who)
      speaker=name.empty? ? '行 车 记 录' : name
      mark(:gem,414,595,15,15,GOLD,MENU+5)
      label(434,594,speaker,26,GOLD,:left,MENU+7,true)
      label(1343,594,format('%02d  /  %02d',s.page+1,s.lines.length),19,MUTE,:right,MENU+7)
      box(414,621,929,1,EDGE,MENU+5)
      n=[255,145+(@clock-s.changed_at)*1200].min
      rows(text,34).each_with_index do |str,k|
        label(414,659+k*40,str,26,WHITE,:left,MENU+7,false,false,n)
      end
      button(:advance,89,554,1260,258) unless s.choice_open
      if s.choice_open
        button(:previous,411,757,145,44)
        label(414,779,"←  返回",18,MUTE,:left,MENU+6)
        label(1333,779,"↑ ↓  选择     ·     回车或 F 确认",19,GOLD,:right,MENU+6,true)
      else
        if s.page>0
          button(:previous,404,757,139,46)
          label(414,779,"←  上一句",18,MUTE,:left,MENU+6)
        end
        action="继续"
        if s.page+1==s.lines.length
          action=s.replay ? "返回" : (s.opts.empty? ? "继续" : "作出选择")
          if s.replay && !s.opts.empty?
            txt=s.opts[@g.record[key.to_s]]
            label(588,777,"当时选择了「#{txt}」",18,AQUA,:left,MENU+6)
          end
        end
        label(1299,779,"回车 / F   #{action}",19,WHITE,:right,MENU+6,true)
        mark(:arrow,1329+3*Math.sin(@clock*4.2),778,26,24,GOLD,MENU+6)
      end
      if key==:crash && s.impact_at
        t=@clock-s.impact_at
        box(0,0,W,H,0xffebbe,MENU+14,185*(1-t/0.82)) if t<0.82
      end
    end

    def city_map
      idx=@scene.index
      z=MENU
      panel(58,32,1324,800,NIGHT,EDGE,z+1,253,23)
      heading(95,81,:compass,'重生市交通图',@g.chapter+'    ·    '+@g.objective_text,1246)
      base=file('Expedition/streets/map')
      put(base,487,424,768,608,z+3,[0,0,576,456])
      box(103,730,768,67,GLASS,z+3)
      put(base,480,764,416,64,z+4,[42,501,312,48])
      label(129,763,"地下铁路网",18,@g.done?(:arch) ? WHITE : MUTE,:left,z+5)
      label(847,763,@g.done?(:arch) ? "旧线已开放" : "主线开放",17,GOLD,:right,z+5)
      project=lambda { |x,y| y>160 ? [216+x*4,732+4*(y-167)] : [103+x*4,120+y*4] }
      trail=@g.free? ? [] : @g.world.trail(@g.hero,@g.waypoint,400)
      trail.each_with_index do |(a,b),i|
        next unless i%2==0
        u,v=project.call(a,b)
        mark(:disc,u,v,5,5,GOLD,z+6)
      end
      @g.world.places.each_with_index do |xy,i|
        u,v=project.call(*xy)
        col=@g.beacons.include?(i) ? AQUA : WHITE
        line=i==idx ? GOLD : EDGE
        if i!=8
          panel(u-68,v-62,136,36,INK,line,z+6,240,10)
          label(u,v-44,City::DISTRICTS[i],19,i==idx ? GOLD : WHITE,:center,z+7,true)
        end
        mark(:disc,u,v,23,23,NIGHT,z+7)
        mark(:gem,u,v,19,19,col,z+8)
        mark(:ring,u,v,39,39,GOLD,z+8) if i==idx
        button([:place,i],u-65,i==8 ? v-22 : v-62,130,i==8 ? 46 : 80)
        yy=128+i*52
        hot=button([:place,i],913,yy,424,45)
        panel(913,yy,424,45,i==idx ? GLASS : INK,hot ? WHITE : line,z+3,255,10)
        mark(:gem,939,yy+23,17,17,col,z+5)
        label(966,yy+22,City::STOPS[i],20,WHITE,:left,z+5,i==idx)
        label(1310,yy+22,@g.beacons.include?(i) ? "已开通" : "未到访",16,col,:right,z+5)
      end
      u,v=project.call(*@g.destination)
      mark(:pin,u,v-13,36,36,GOLD,z+10) unless @g.free?
      u,v=project.call(@g.hero.x,@g.hero.y)
      mark(:disc,u,v,27,27,INK,z+10)
      mark(:arrow,u,v,28,28,WHITE,z+11,255,degrees(*@g.hero.forward))
      label(914,613,'白箭头为当前位置    ·    金色为当前目标',18,MUTE,:left,z+6)
      if idx!=8 || @g.done?(:arch)
        choice(:pin,913,646,424,57,@g.pin==idx ? "回车   恢复任务指引" : '回车   指路到此站',false)
      else
        label(914,675,"完成学校调查后开放旧线。",19,MUTE,:left,z+6)
      end
      if @g.can_travel?(idx)
        choice(:travel,913,717,424,63,"F    乘救援巴士并补给",true)
      else
        s= @g.step==:quay ? '罗婶同行时，需步行去码头。' : '脱战后可前往已到访的城区。'
        label(914,752,s,19,GOLD,:left,z+5)
      end
    end

    RECAP=[
      "你和皮卡丘搭上开往重生市的夜车。", "车站报告疏散完毕。阿满坚信，还有人敲响了铁轨。",
      "演习录音被当作现场广播。线索指向流星队占据的苔水工厂。",
      "临时票上写着一个零。去找在旧铁路沿线生活的人。",
      "地下有活人，可通往他们的楼梯已经被巨大的树根封住。",
      "巨蔓藤自由了。要找到藏在老地图里的站，得先拿到两枚徽章。",
      "你们已经查出了地下候车室的位置。并非每个人都能自己走上来。",
      "十三个人都已离开站台，还有一张票等着物归原主。"
    ]
    def journal
      z=MENU
      idx=@scene.index
      panel(106,50,1228,764,NIGHT,EDGE,z+1,254,23)
      heading(152,110,:feather,'案件簿',"卷一   零号站台     /     徽章    #{@g.badge_count} / 2",1135)
      history=@scene.mode==:log
      [['线索与任务',!history],['对话回看',history]].each_with_index do |(txt,sel),i|
        x=156+i*201
        button(:tab,x,159,185,47) unless sel
        label(x+91,179,txt,22,sel ? GOLD : MUTE,:center,z+6,true)
        box(x,205,185,3,sel ? GOLD : EDGE,z+4)
      end
      label(1280,180,'← →  切换     ↑ ↓  选择     回车  确认',18,MUTE,:right,z+5)
      if history
        h=@scene.history
        page=idx/8
        h[page*8,8].each_with_index do |id,k|
          n=page*8+k
          ch,_,_,title=City::BEATS[id]
          y=233+k*60
          hot=button([:entry,n],156,y,1119,53)
          panel(156,y,1119,53,GLASS,idx==n ? GOLD : hot ? WHITE : GLASS,z+4,254,10)
          label(184,y+27,City::CHAPTERS[ch],19,idx==n ? GOLD : AQUA,:left,z+5)
          label(495,y+27,title,21,WHITE,:left,z+5,true)
          option=City::SCRIPT[id][:options][@g.record[id.to_s]]
          label(1244,y+27,option || '回看',18,MUTE,:right,z+5)
        end
        return label(W/2,454,'完成场景后，可在这里重读对白。',22,MUTE,:center,z+6) if h.empty?
        button(:prev_page,508,721,108,67);button(:next_page,818,721,108,67)
        label(W/2,755,"上一页           #{page+1}   /   #{(h.size+7)/8}           下一页",20,WHITE,:center,z+5)
        return
      end
      [@g.story_goal,@g.side(1),@g.side(2)].each_with_index do |id,i|
        y=246+i*145
        hot=button([:entry,i],156,y,473,130)
        panel(156,y,473,130,GLASS,i==idx ? GOLD : hot ? WHITE : EDGE,z+4,254)
        t=[@g.chapter,'委托   遗失的车铃','委托   街灯与饭盒'][i]
        label(179,y+28,t,19,i==0 ? GOLD : AQUA,:left,z+5,true)
        label(604,y+29,"追踪中",16,GOLD,:right,z+5) if @g.task==i && !@g.pin
        title=id ? City::BEATS[id][3] : '已完成'
        title='卷一已完结' if i==0 && @g.done?(:home) && @g.done?(id)
        label(179,y+68,title,23,WHITE,:left,z+5,true)
        s=id ? City::DISTRICTS[@g.world.zone(*@g.location(id))] : (i==1 ? '获得疾风围巾' : '夜市恢复照明')
        label(179,y+105,s,17,MUTE,:left,z+5)
      end
      label(169,737,'回车追踪任务   ·   靠近目标后按 F',19,GOLD,:left,z+6)
      label(680,271,@g.done?(:home) ? @g.ending : '上回进展',26,GOLD,:left,z+6,true)
      s=@g.done?(:home) ? "卷一已完结。可以探望姐弟俩，也可以去珊瑚码头邀请岛上的伙伴。" : RECAP[City::BEATS[@g.step][0]]
      rows(s,27).each_with_index { |q,j| label(680,324+36*j,q,21,WHITE,:left,z+5) }
      box(680,418,587,1,EDGE,z+4)
      label(680,464,'证物与纪念品',25,AQUA,:left,z+6,true)
      @g.evidence.each_with_index do |item,i|
        x=681+i%2*292; y=511+i/2*49
        mark(:gem,x+7,y,13,13,GOLD,z+5)
        label(x+31,y,item,20,WHITE,:left,z+6)
      end
    end
  end
end
