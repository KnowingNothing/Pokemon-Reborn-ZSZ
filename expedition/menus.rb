module Azure
  class Canvas
    def choice(key,x,y,w,h,str,active)
      hot=button(key,x,y,w,h)
      color=active ? INK : WHITE
      panel(x,y,w,h,active ? GOLD : INK,hot ? WHITE : active ? 0xffeeae : EDGE,MENU+6,247,14)
      label(x+26,y+h/2,str,22,color,:left,MENU+8,active)
      mark(:arrow,x+w-32,y+h/2,27,26,color,MENU+8,active ? 250 : 132)
    end

    def heading(x,y,kind,str,detail,w)
      mark(kind,x+22,y,44,44,GOLD,MENU+4)
      label(x+58,y,str,32,WHITE,:left,MENU+5,true)
      label(x+w-155,y,detail,19,MUTE,:right,MENU+5)
      hot=button(:back,x+w-122,y-21,122,42)
      panel(x+w-122,y-21,122,42,PANEL,hot ? GOLD : EDGE,MENU+3)
      label(x+w-61,y,"Esc  返回",19,WHITE,:center,MENU+5)
    end

    def chart
      idx=@scene.index
      panel(28,28,W-56,H-56,INK,EDGE,MENU+1,254,22)
      heading(58,76,:compass,"蔚蓝岛",@g.objective,W-116)
      b=file("Expedition/land/map")
      put(b,538,464,960,672,MENU+3)
      mark(:compass,121,210,74,74,GOLD,MENU+4)
      label(121,161,"北",17,WHITE,:center,MENU+5)
      label(83,765,"白色箭头为当前位置",17,WHITE,:left,MENU+5)
      @g.world.places.each_with_index do |(x,y),i|
        u=58+x*3; v=128+y*3
        open=@g.beacons.include?(i)
        tint=open ? AQUA : WHITE
        line=i==idx ? GOLD : EDGE
        mark(:ring,u,v,46,46,line,MENU+5) if i==idx
        mark(:gem,u,v,38,38,INK,MENU+4)
        mark(:gem,u,v,28,28,i==@g.pin ? GOLD : tint,MENU+6)
        panel(u-65,v-68,130,41,INK,line,MENU+5,236,11)
        label(u,v-47,PLACES[i],19,i==idx ? GOLD : WHITE,:center,MENU+6,true)
        button([:place,i],u-65,v-68,130,92)
        y0=129+i*65
        hot=button([:place,i],1040,y0,339,57)
        panel(1040,y0,339,57,i==idx ? 0x244852 : PANEL,hot ? WHITE : line,MENU+4,255,12)
        mark(i==@g.pin ? :pin : :gem,1067,y0+29,22,22,i==@g.pin ? GOLD : tint,MENU+5)
        label(1090,y0+29,PLACES[i],21,WHITE,:left,MENU+6,i==idx)
        mark(:feather,1240,y0+29,32,32,GOLD,MENU+6) if @g.flags.include?(i)
        label(1356,y0+29,open ? '已点亮' : '未到访',17,open ? AQUA : MUTE,:right,MENU+6)
      end
      u=58+@g.hero.x*3; v=128+@g.hero.y*3
      mark(:disc,u,v,26,26,INK,MENU+8)
      mark(:arrow,u,v,26,28,WHITE,MENU+9,255,degrees(*@g.hero.forward))
      id=LEGENDS[idx]
      goal=id ? "守护者   #{SPECIES[id][0]}" : ["营地休整与补给",(@g.scarf? ? "已获得疾风围巾" : "往西进迷宫寻找疾风围巾"),nil,nil,nil,"收集羽毛后去灯塔"][idx]
      label(1044,549,goal,22,GOLD,:left,MENU+5,true)
      label(1044,584,"野生   #{POOLS[idx].first(2).map { |k| SPECIES[k][0] }.join('、')}等",18,MUTE,:left,MENU+5)
      choice(:pin,1040,618,339,58,"回车   #{@g.pin==idx ? '取消指引' : '指引方向'}",true)
      if @g.beacons.include?(idx) && !@g.battle?
        choice(:travel,1040,688,339,58,"F    传送并休整",false)
      else
        label(1045,717,@g.battle? ? "交战中不可传送" : "靠近信标后可传送",19,MUTE,:left,MENU+5)
      end
      label(1044,780,"↑ ↓  选择地点     ·     探险已暂停",17,MUTE,:left,MENU+6)
    end

    def turn_controls(x,y,z)
      [[:turn_left,-1,'‹'],[:turn_right,1,'›']].each do |key,side,text|
        cx=x+side*76;hot=button(key,cx-21,y-18,42,36)
        label(cx,y,text,27,hot ? GOLD : WHITE,:center,z,true)
      end
      label(x,y,'Q / E  旋转',16,MUTE,:center,z)
    end

    def team
      idx=@scene.index
      id=@g.roster.keys[idx]; name,type=SPECIES[id]
      known=@g.bag.key?(id)
      col=TYPES[type][1]
      panel(52,40,1336,784,INK,EDGE,MENU+1,252,22)
      heading(86,94,:feather,"伙伴手册","已收集  #{@g.bag.size} / #{@g.roster.size}     ·     队伍等级  #{@g.level}",1268)
      stride=108; page=idx/30
      @g.roster.keys.slice(page*30,30).each_with_index do |key,j|
        i=page*30+j
        u=84+j%6*135; v=154+j/6*stride
        found=@g.bag.key?(key)
        hot=button([:select,i],u,v,125,stride-9)
        panel(u,v,125,stride-9,i==idx ? 0x255361 : PANEL,i==idx ? GOLD : hot ? WHITE : found ? EDGE : PANEL,MENU+4)
        icon(key,u+63,v+(@g.city? ? 29 : 38),(@g.city? ? 74 : 91),MENU+5,!found)
        label(u+62,v+stride-36,SPECIES[key][0],18,found ? WHITE : MUTE,:center,MENU+6)
        mark(:gem,u+106,v+16,14,14,AQUA,MENU+7) if key==@g.pet.id
      end
      pages=(@g.roster.size+29)/30
      choice(:page_prev,85,697,152,40,'‹  上一页',false)
      label(303,716,"#{page+1} / #{pages}",18,MUTE,:center,MENU+6)
      choice(:page_next,366,697,152,40,'下一页  ›',false)
      label(92,763,"方向键  选择     回车  上阵     ·     探险已暂停",18,MUTE,:left,MENU+6)
      hot=button(:avatar,629,734,254,56)
      panel(629,734,254,56,PANEL,hot ? GOLD : EDGE,MENU+4)
      walker(AVATARS[@g.avatar]+"_walk",0,0,657,783,36.0,MENU+6)
      label(694,762,"C    更换训练家",20,WHITE,:left,MENU+6)
      panel(910,154,444,636,PANEL,EDGE,MENU+3,255)
      if @scene.outfit
        z=MENU+5
        label(946,196,'林渡',30,WHITE,:left,z,true)
        label(1320,196,format('%02d   /   %02d',@g.avatar+1,AVATARS.size),19,GOLD,:right,z)
        mark(:glow,1132,308,376,210,AQUA,z-1,72)
        fitted(art_file('people/'+AVATARS[@g.avatar]+'-face'),1132,316,355,190,z)
        box(944,420,376,1,EDGE,z)
        model_preview(AVATARS[@g.avatar],true,1132,691,245,z)
        turn_controls(1132,730,z)
        return
      end
      label(946,199,name,30,WHITE,:left,MENU+5,true)
      mark(type,1263,199,33,33,col,MENU+5)
      label(1330,199,TYPES[type][0],18,col,:right,MENU+6,true)
      mark(:glow,1132,344,340,240,col,MENU+4,83)
      model_preview(id,false,1132,417,177,MENU+5)
      turn_controls(1132,431,MENU+6)
      if known
        label(946,461,"体力   #{@g.heart(id)} / #{@g.max_hp(id)}",18,MUTE,:left,MENU+5)
        bar(1124,457,187,9,@g.heart(id).to_f/@g.max_hp(id),AQUA,MENU+5)
      else
        place=(LEGENDS.key(id) || (id=="mew" ? 5 : POOLS.index { |a| a.include?(id) }))
        parent=Evolution::ROUTES.find { |_,rs| rs.any? { |to,_| to==id } }
        where=parent ? SPECIES[parent[0]][0]+'进化' : (@g.city? ? city_origin(id) : place ? PLACES[place] : '野外')
        label(946,461,"寻找地点    #{where}",20,GOLD,:left,MENU+5)
      end
      passive=@g.campaign? && PASSIVES[KIN.fetch(id,id)]
      label(946,505,passive ? "特性　#{passive}" : TYPES[type][3],17,col,:left,MENU+6)
      if known && @g.campaign?
        held=@g.partner_record(id)['held']
        label(948,680,"H　携带物　#{held ? City::Satchel::ITEMS[held][1] : '未装备'}",18,GOLD,:left,MENU+7)
        button(:held,942,657,377,43)
      end
      3.times do |i|
        move=@g.move_for(id,i)[1]
        v=556+i*47
        tag(959,v,%w[J K L][i],MENU+6,col)
        label(991,v,move,19,WHITE,:left,MENU+6)
        label(1312,v,"#{%w[点攻 直线 范围][i]}   #{@g.move_cd(id,i)} 秒",17,MUTE,:right,MENU+6)
      end
      if known && !@g.evolution_options(id).empty?
        choice(:develop,945,758,374,42,'F    进化与形态',false)
      end
      if known && id!=@g.pet.id && @g.swap_at<=@now
        choice(:equip,945,701,374,56,'回车   上阵',true)
      else
        desc= !known ? (id=='mew' ? '集齐羽毛后调查灯塔' : LEGENDS.value?(id) ? '在石坛发起挑战，获胜后加入' : '半血或倒下后，靠近按 E 收服') :
             (id==@g.pet.id ? '当前伙伴' : '切换冷却中，稍后再试')
        if @g.city? && !known
          desc='通关后可在码头邀请岛上伙伴' if LEGENDS.value?(id) || id=='mew'
          desc='调查街坊的传闻' if CITY_SPECIES.key?(id)
          desc='在联盟大厅登记后加入' if SPECIES.keys.first(4).include?(id)
        end
        label(1132,729,desc,20,known ? AQUA : GOLD,:center,MENU+6,true)
      end
    end

    def evolution_panel
      id=@scene.subject; options=@g.evolution_options(id); selected=options.fetch(@scene.index)
      ready,rule=@g.evolution_rule(id,selected)
      panel(95,42,1250,782,INK,EDGE,MENU+1,254,20)
      heading(135,95,:gem,SPECIES[id][0]+' · 成长', "调查点  #{@g.training['credits']}",1168)
      label(141,156,'选择进化方向或战斗形态',23,GOLD,:left,MENU+5,true)
      options.each_with_index do |option,i|
        active=@scene.index==i
        text=option[2]+(@g.partner_record(id)['attuned']==option[1] ? '  ·  已装备' : '')
        choice([:method,i],140,198+i*53,460,46,text,active)
      end
      subject=selected[0]==:fairy ? id : selected[1]
      z=MENU+5
      mark(:glow,942,358,430,260,TYPES[SPECIES[id][1]][1],z-1,85)
      model_preview(subject,false,942,478,233,z)
      label(942,520,selected[2],27,WHITE,:center,z,true)
      label(942,572,rule,19,ready ? AQUA : GOLD,:center,z)
      label(942,610,'野外获胜或收服、赢得道馆战可得调查点',17,MUTE,:center,z)
      label(942,643,selected[0]==:equip_form ? '战斗中按 U 超级进化，牵绊形态在击倒时触发' : '进化保留成长记录和当前体力',17,MUTE,:center,z)
      if ready && !@g.battle?
        choice(:confirm,759,704,366,60,selected[0]==:evolve ? '回车   确认进化' : '回车   确认选择',true)
      else
        label(942,736,@g.battle? ? '脱离战斗后可更改' : '条件尚未满足',22,GOLD,:center,z)
      end
    end

    def pause
      panel(174,88,1092,688,INK,EDGE,MENU+1,251,24)
      heading(212,145,:compass,'探险指南',"探险已暂停    ·    #{@g.region}",1014)
      box(213,196,1008,2,EDGE,MENU+3)
      hot=button(:contours,221,717,192,51)
      label(307,741,"V    #{@g.contours ? '加深轮廓' : '原画轮廓'}",18,hot ? GOLD : AQUA,:center,MENU+6)
      hot=button(:fullscreen,423,717,145,51)
      label(490,741,"G    切换全屏",18,hot ? GOLD : AQUA,:center,MENU+6)
      if @g.city?
        label(223,242,@g.chapter,25,GOLD,:left,MENU+5,true)
        label(223,293,"M 世界地图，X 街区，B 背包。",20,WHITE,:left,MENU+6)
        label(223,327,"H 开关指路，N 追踪任务或回看。",20,WHITE,:left,MENU+6)
        label(223,361,"靠近门口或发现物后按 F。",20,WHITE,:left,MENU+6)
      else
        label(223,242,'三色羽毛与失落的灯塔',25,GOLD,:left,MENU+5,true)
        label(223,293,'去峡谷、雪山和雷鸣遗迹的石坛',20,WHITE,:left,MENU+6)
        label(223,327,'按 F 挑战三只守护者。集齐羽毛',20,WHITE,:left,MENU+6)
        label(223,361,'后去海岸点亮灯塔，寻找梦幻。',20,WHITE,:left,MENU+6)
      end
      [:back,:music,:title,:quit].each_with_index do |action,i|
        txt=['继续探险',@g.music ? '关闭声音' : '打开声音','保存并返回标题','保存并退出'][i]
        choice(action,222,422+i*74,344,58,txt,@scene.index==i)
      end
      [
        ["WASD  /  Shift","训练家移动  /  按住奔跑"],
        ["方向键 / R / Y","移动伙伴 / 召回 / 招呼伙伴"],
        ["J  K  L","点攻、直线、范围  ·  可按住"],
        ["鼠标左键",@g.city? ? "行动时点地面走，交战时点敌人锁定" : "点敌人锁定，再点一次取消"],
        ["鼠标右键","点空地让伙伴驻守，R 召回"],
        ["空格","双方闪避，短暂无敌"],
        ["Q  /  E","伤药治疗双方  /  投球收服"],
        ["Tab  /  T","切换伙伴  /  自动点攻开关"],
        ["F  /  M  /  P","交互  /  地图  /  伙伴手册"],
      ].each_with_index do |(k,info),i|
        y=234+i*43
        label(626,y,k,18,AQUA,:left,MENU+6,true)
        label(806,y,info,20,WHITE,:left,MENU+6)
      end
      box(626,609,563,1,EDGE,MENU+5)
      label(626,641,"落在红圈或红条内会受伤，红边地面效果来自敌方。",18,MUTE,:left,MENU+6)
      label(626,678,"先用水系招式铺水，再切换电系或冰系触发连招。",18,MUTE,:left,MENU+6)
      label(626,715,"半血或倒下 12 秒内可投球，伤药和精灵球可补给。",18,MUTE,:left,MENU+6)
    end
  end
end
