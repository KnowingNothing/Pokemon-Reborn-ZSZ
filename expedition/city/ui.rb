require_relative 'night_stage'
require_relative 'bag_ui'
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
      paired_figures(:you,@g.pet.id,1141,800,500,306,26)
      @cell=45
      city_weather
    end

    def city_origin(id)
      return '联盟大厅' if SPECIES.keys.first(4).include?(id)
      return '苔水工厂检修道' if id=='magnemite'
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
      faces={you:(AVATARS[@g.avatar].start_with?('girl') ? 1 : 0),zhou:2,kid:3,he:4,ame:5,julia:6,cain:7}
      faces[:lin]=faces[:you]
      if (i=faces[who])
        put(file(CITY_ART+'travelers'),216,684,231,231,MENU+6,[(i%4)*400,(i/4)*400,400,400])
      elsif illustrated_person?(who) || who==:aspect || who==:copy || @collection['mon'].key?(who.to_s)
        id=who==:aspect ? 'arceus' : who==:copy ? 'meowth' : art_person(who)
        fitted(art_file('portraits/'+id),216,684,282,231,MENU+6)
      else
        mark(:compass,219,688,135,135,GOLD,MENU+6,184)
        mark(:ring,219,688,172,172,WINDOWS[5],MENU+5,66)
      end
    end
    def rows(text,n)
      text.scan(/.{1,#{n}}[，。！？、」”……]?/)
    end
    def dialogue
      s=@scene; key=s.script_id; who,words,_,_,cue,shot=s.lines[s.page]
      cut=City::CUTS[key] unless s.reel?
      if cut && shot
        night_stage(cut,shot)
      else
        cinematic(key)
        clue(cue) unless s.choice_open
      end
      if shot && shot['kind'] && !s.choice_open
        kind=shot['kind']
        return if kind=='title'
        if %w[instruction knob insert release].include?(kind)
          copy={'knob'=>'F　顺时针拧开右盘音量','release'=>'走到歪斜信号灯旁，按 F 与阿满交谈。',
                'instruction'=>'右键或 R 指派伙伴守青板。站上金板，保持一秒。',
                'insert'=>'铁路家属　·　沈禾'}.fetch(kind)
          panel(279,673,882,83,PAPER,NIGHT_INK,MENU,255,9)
          label(W/2,715,copy,25,NIGHT_INK,:center,MENU+3,true)
          button(kind=='knob' ? :knob : :advance,279,673,882,83)
        elsif !%w[black silence derail].include?(shot['cue'])
          desc=words.gsub(/【sfx_.*?】/,'').gsub(/【([!?♥💢])】/,'').gsub(/【([^】]+)】/,'\\1')
          desc=desc.sub(/\A屏幕右侧弹出手机聊天框/,'收到消息　').sub(/\A镜头从/,'从')
          panel(85,685,1270,78,0x1b2936,0x78878e,MENU,227,7)
          rows(desc,53).each_with_index { |line,i| label(W/2,desc.size>53 ? 707+i*26 : 724,line,22,PAPER,:center,MENU+3) }
        end
        return
      end
      panel(52,548,1336,272,NIGHT_INK,NIGHT_INK,MENU+1,255,12)
      panel(58,554,1324,260,PAPER,0xb7a889,MENU+2,255,10)
      panel(70,566,292,235,0xd3d2be,0x5f6267,MENU+3,255,7)
      portrait(who)
      name=City::Stories.who(who)
      name='林渡' if who==:you
      name='行车记事' if name.empty?
      label(401,592,name,28,0x315660,:left,MENU+7,true)
      label(1331,593,format('%02d / %02d',s.page+1,s.lines.size),17,0x716b68,:right,MENU+7)
      box(401,613,925,2,0xc7bca8,MENU+6)
      if shot && (shot['direction']=='文字' || shot['direction']=='归航')
        label(532,593,shot['direction'],17,0x6e6863,:left,MENU+7)
      end
      female=AVATARS[@g.avatar].start_with?('girl')
      shown=words.gsub('大哥哥/大姐姐',female ? '大姐姐' : '大哥哥').gsub('哥/姐',female ? '姐' : '哥')
      rows(shown,35).each_with_index { |line,i| label(401,652+i*39,line,25,NIGHT_INK,:left,MENU+7) }
      if s.choice_open
        if cut && cut['choice_ui']=='adoption'
          %w[bulbasaur cyndaquil mudkip pikachu].each_with_index do |id,i|
            x=90+i*323; active=i==s.index
            panel(x,316,300,180,active ? 0xfff2cb : PAPER,active ? SEAL : NIGHT_INK,MENU+11,254,8)
            icon(id,x+150,374,84,MENU+13)
            label(x+150,456,s.opts[i],20,NIGHT_INK,:center,MENU+14,true)
            button([:vote,i],x,316,300,180)
          end
        else
          s.opts.each_with_index do |opt,i|
            y=523-(s.opts.size-i)*63
            panel(599,y,765,56,i==s.index ? 0xffe3aa : PAPER,i==s.index ? SEAL : NIGHT_INK,MENU+12,255,6)
            label(625,y+28,opt,22,NIGHT_INK,:left,MENU+14,i==s.index)
            button([:vote,i],599,y,765,56)
          end
        end
        label(1321,780,'选择后按 F 或回车',17,SEAL,:right,MENU+8,true)
      else
        button(:advance,60,553,1320,259)
        label(1293,779,'F　继续',17,0x645b59,:right,MENU+8)
        mark(:arrow,1321,779+3*Math.sin(@clock*5),18,18,SEAL,MENU+9,255,-90)
      end
      if s.page>0 || s.choice_open
        button(:previous,391,756,130,43)
        label(403,778,'←　上一句',17,0x6b6665,:left,MENU+8)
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
    def ecology_book
      panel(128,77,1184,709,PAPER,NIGHT_INK,MENU,255,10)
      label(169,130,'沿途的五个约定',34,NIGHT_INK,:left,MENU+5,true)
      City::Satchel::ECOLOGY.each_with_index do |(code,name,steps),i|
        y=201+i*89; key=@g.ecology_goal(i)
        panel(166,y,1106,71,i==@scene.index ? 0xead5a9 : 0xeee4cd,NIGHT_INK,MENU+2,255,5)
        label(189,y+35,code,18,0x5c645c,:left,MENU+4)
        label(268,y+35,name,24,NIGHT_INK,:left,MENU+4,true)
        label(1235,y+35,key ? City::BEATS[key][3] : '已完成',20,0x465c5c,:right,MENU+4)
        button([:eco,i],166,y,1106,71)
      end
      label(172,724,'F　标在地图上　　 E / Esc　回到案件簿',19,NIGHT_INK,:left,MENU+5)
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
      button(:ecology,755,154,230,52)
      label(848,179,'E　生态手记',20,GOLD,:center,z+6,true)
      button(:witnesses,555,154,195,52)
      label(651,179,'C   旅人证词',21,AQUA,:center,z+6,true)
      label(1280,180,'↑ ↓　选择　　回车　确认',18,MUTE,:right,z+5)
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
