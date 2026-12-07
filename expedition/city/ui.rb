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
      choice(:city,x,464,427,70,@scene.started ? "继续旅程    ·    世界与重生市" : "登上夜车    ·    重生市主线",@scene.index==0)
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
      if CITY_SPECIES.key?(id)
        k=City::LOOT.key(id)
        return City::DISTRICTS[City.outer(@g.world.zone(*@g.location(k)))]
      end
      mon=@g.wild.find { |w| w.id==id && !w.trial }
      mon ? City::DISTRICTS[@g.world.zone(*mon.home)] : '蔚蓝岛'
    end

    def cinematic(key)
      return story_scene if @scene.reel?
      cut=[:train,:brake,:shelter,:account].include?(key)
      if cut || @scene.replay
        if cut
          b=file(CITY_ART+'arrival')
          row=[:train,:brake].include?(key) ? 0 : 629
          put(b,W/2+22*Math.sin(@clock*0.19),375,1608,802,1,[0,row,1254,624])
        else
          spot=City.area(*City::POINT[City::BEATS[key][1]])
          b=spot>=17 ? paper(spot) : file(CITY_ART+'cityvista')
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
      return story_portrait(who) if @scene.reel? && !City::CAST.key?(who)
      index=[:ning,:zhou,:mum,:dad].index(who)
      if index
        b=file('Expedition/city/globe/house')
        t=b.width/2
        put(b,219,683,287,229,MENU+6,[index%2*t+2,index/2*t+12,t-4,(t*0.80).to_i])
        return
      elsif who==:aspect
        put(aspect,219,678,231,231,MENU+6)
        return
      end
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
      name=City::Stories.who(who)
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
      speaker=name.empty? ? (City::TIDE_BEATS.key?(key) ? '旅 途' : '行 车 记 录') : name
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

    RECAP=[
      "你和皮卡丘搭上开往重生市的夜车。", "车站报告疏散完毕。阿满坚信，还有人敲响了铁轨。",
      "演习录音被当作现场广播。线索指向流星队占据的苔水工厂。",
      "临时票上写着一个零。去找在旧铁路沿线生活的人。",
      "地下有活人，可通往他们的楼梯已经被巨大的树根封住。",
      "巨蔓藤自由了。要找到藏在老地图里的站，得先拿到两枚徽章。",
      "你们已经查出了地下候车室的位置。并非每个人都能自己走上来。",
      "十三个人都已离开站台，还有一张票等着物归原主。"
    ]
    def tide_journal(idx)
      choices=[['本地调查',@g.objective,'回车返回探索'],
               ['重生市 · 已暂存',City::BEATS[@g.side(@g.task)||@g.story_goal][3],'回车在世界图上选中重生市'],
               ['远方的来信', '查阅云下新亮起的地点', '回车查看世界图']]
      z=MENU+5
      choices.each_with_index do |(group,title,note),i|
        y=244+i*148
        hot=button([:entry,i],156,y,480,130)
        panel(156,y,480,130,GLASS,i==idx ? GOLD : hot ? WHITE : EDGE,z)
        label(180,y+28,group,19,AQUA,:left,z+2,true)
        label(180,y+70,title,23,WHITE,:left,z+2,true)
        label(180,y+104,note,18,MUTE,:left,z+2)
      end
      label(694,262,'家书  ·  门外的人',28,GOLD,:left,z+3,true)
      City::TIDE_ORDER.each_with_index do |beat,i|
        y=319+i*45
        complete=@g.done?(beat)
        active=beat==@g.tides || (beat==:hinge && @g.tides==:sun)
        col=complete ? AQUA : (active ? GOLD : EDGE)
        mark(complete ? :gem : :ring,705,y,16,16,col,z+2)
        title=complete ? City::BEATS[beat][3] : (active ? @g.objective : '尚未经历')
        label(734,y,title,21,complete || active ? WHITE : MUTE,:left,z+2)
      end
      label(170,742,'Tab  可回看对话和选择',18,GOLD,:left,z+2)
    end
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
      button(:witnesses,555,154,195,52)
      label(651,179,'C   旅人证词',21,AQUA,:center,z+6,true)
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
      return tide_journal(idx) if @g.abroad?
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
