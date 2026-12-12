module Azure
  class Canvas
    def hud
      if @g.city?
        if @g.battle?
          city_tracker
          commands
        else
          exploration_hud
        end
      else
        companion
        minimap
        commands
      end
      if @g.note && @now<@g.note_until
        text=@g.note
        width=[924,[338,text.length*20+80].max].min
        y=(@g.zone==5 && !@g.battle?) ? H-278 : 144
        panel((W-width)/2,y,width,52,INK,EDGE)
        label(W/2,y+26,text,20,WHITE,:center)
      end
      return if @g.city? && !@g.battle? && !@g.station && !@g.nearest_home
      if (home=@g.nearest_home)
        pill(25,H-201,285,'F','进入'+home.title,[:home_door,home.id],GOLD)
      end
      prompt=@g.station unless @g.battle?
      if prompt
        box_prompt(:use,"F",@g.instruction(prompt))
      elsif @g.capture_target && (@g.campaign? ? @g.count_item(@g.quick_item(1)) : @g.balls)>0
        box_prompt(:throw,"E","收服#{@g.capture_target.name}")
      elsif !@g.battle? && !@g.greeting && @g.hero.distance(@g.pet)<[3.0,companion_spacing(@g).to_f+0.45].max
        box_prompt(:greet,"Y","招呼#{@g.pet.name}")
      elsif @g.battle? && !@g.focus
        panel(W/2-218,23,436,44,INK,GOLD)
        label(W/2,45,"伙伴够不到对手   ·   右键指挥它绕到侧面",19,WHITE,:center)
      elsif @g.battle?
        v=@g.locked && @g.focus==@g.locked ? "已锁定#{@g.locked.name}" : "交战中"
        panel(W/2-93,23,186,44,INK,0xe7a268)
        mark(:target,W/2-66,45,26,26,RED,UI+7)
        label(W/2+13,45,v,18,WHITE,:center,UI+8,true)
      end
      if !@g.city? && @g.xp==0 && @g.hero.at(*@g.world.places[0])<7.8 && !@g.battle?
        panel(W/2-192,25,384,50,INK,EDGE)
        label(W/2-18,50,"WASD 移动   ·   沿小径向东试招",20,WHITE,:center)
        mark(:arrow,W/2+159,50,29,29,GOLD,UI+4)
      end
    end

    def box_prompt(action,key,line)
      w=[180,line.length*23+89].max
      u=W/2-w/2; v=H-201
      if @g.city?
        places=[[u,v],[u,H-65],[u,H-330],[[u-w-40,20].max,v],[[u+w+40,W-w-20].min,v]]
        u,v=places.find do |x,y|
          party_bounds.none? { |l,t,r,b| x+w>l-10 && x<r+10 && y+54>t-10 && y<b+10 }
        end || places.first
      end
      hot=button(action,u,v,w,54)
      panel(u,v,w,54,INK,hot ? WHITE : GOLD)
      tag(u+32,v+27,key,UI+5,GOLD)
      label(u+58,v+27,line,20,WHITE,:left,UI+7,true)
    end
    def companion
      p=@g.pet
      hot=button(:party,24,24,314,134)
      panel(24,24,314,134,INK,hot ? GOLD : EDGE)
      tint=TYPES[p.type][1]
      mark(:disc,78,78,88,88,0x234650,UI+1)
      mark(:ring,78,78,88,88,tint,UI+3,190)
      icon(p.id,78,68,99,UI+4)
      mark(:disc,109,108,32,32,INK,UI+5)
      mark(p.type,109,108,23,23,tint,UI+6)
      label(137,52,p.name,24,WHITE,:left,UI+6,true)
      label(319,53,"Lv.#{@g.level}",18,GOLD,:right,UI+6,true)
      bar(138,77,180,13,p.hp.to_f/p.max,p.hp<p.max*0.4 ? RED : AQUA)
      bar(138,94,180,4,@g.level==20 ? 1 : (@g.xp%80)/80.0,GOLD)
      label(313,83,"#{p.hp} / #{p.max}",14,INK,:right,UI+7,true) if p.hp==p.max
      label(313,83,"#{p.hp} / #{p.max}",14,WHITE,:right,UI+7,true,true) unless p.hp==p.max
      status=@g.post ? "驻守中" : (@now<@g.manual ? "操控中" : "P   伙伴")
      label(78,137,status,16,(@g.post || @now<@g.manual) ? AQUA : MUTE,:center)
      mark(:trainer,150,128,23,23,GOLD,UI+6)
      bar(169,123,101,9,@g.hero.hp.to_f/@g.hero.max,@g.hero.hp<49 ? RED : GOLD)
      label(318,127,@g.hero.hp,16,GOLD,:right)
    end
    def minimap
      x=W-260; y=24; u=x+118; v=y+106
      hot=button(:map,x,y,236,195)
      panel(x,y,236,195,INK,hot ? GOLD : EDGE)
      mark(:compass,x+27,y+26,29,29,GOLD,UI+3)
      label(x+49,y+26,@g.region,20,WHITE,:left,UI+6,true)
      label(x+217,y+27,"M  地图",16,MUTE,:right)
      b=file("Expedition/land/map")
      hero=@g.hero
      cx=(hero.x*3).round.clamp(78,b.width-78)
      cy=(hero.y*3).round.clamp(39,b.height-39)
      put(b,u,v,216,108,UI+1,[cx-78,cy-39,156,78])
      ax=u+(hero.x*3-cx)*216/156
      ay=v+(hero.y*3-cy)*216/156
      @g.near.each do |w|
        next if w.down
        l=ax+(w.x-hero.x)*216/52; k=ay+(w.y-hero.y)*216/52
        next if (l-u).abs>103 || (k-v).abs>50
        mark(:disc,l,k,9,9,INK,UI+2)
        mark(:disc,l,k,7,7,RED,UI+3)
      end
      @g.world.places.each_with_index do |(px,py),i|
        l=ax+(px-hero.x)*216/52; k=ay+(py-hero.y)*216/52
        next if (l-u).abs>100 || (k-v).abs>45
        mark(:gem,l,k,19,19,INK,UI+4)
        mark(:gem,l,k,14,14,GOLD,UI+5)
      end
      if @g.pin
        px,py=@g.world.places[@g.pin]
        dx,dy=px-hero.x,py-hero.y
        rot=degrees(dx,dy)
        n=hero.at(px,py).round
        mark(:arrow,x+24,y+176,21,24,GOLD,UI+5,255,rot)
        label(x+44,y+176,n<6 ? "已到达#{PLACES[@g.pin]}" : "#{PLACES[@g.pin]}   #{n} 格",16,GOLD)
      else
        label(u,y+176,"已收集   #{@g.bag.length} / #{@g.roster.size} 种",16,GOLD,:center)
      end
      mark(:disc,ax,ay,18,18,INK,UI+6)
      mark(:arrow,ax,ay,16,18,WHITE,UI+7,255,degrees(*hero.forward))
    end

    def pill(x,y,w,key,desc,action,c=WHITE)
      hot=button(action,x,y,w,38)
      panel(x,y,w,38,INK,hot ? GOLD : EDGE,UI,242,12)
      label(x+14,y+19,key,15,c,:left,UI+5,true)
      label(x+w-13,y+19,desc,16,c,:right)
    end
    def commands
      dash=(@g.dodge_at-@now)
      pill(24,H-157,134,'空格',dash>0 ? format("%.1f 秒",dash) : "闪避",:dodge,dash>0 ? MUTE : (@g.scarf? ? GOLD : WHITE))
      pill(166,H-157,138,"ESC",'操作指南',:pause)
      [["item217","伤药",:heal,@g.potions],["item267","精灵球",:throw,@g.balls]].each_with_index do |(id,name,action,n),idx|
        if @g.campaign?
          bound=@g.quick_item(idx)
          name=City::Satchel::ITEMS.fetch(bound)[1]
          n=@g.count_item(bound)
        end
        x=24+idx*144; y=H-111
        hot=button(action,x,y,136,86)
        panel(x,y,136,86,INK,hot ? GOLD : EDGE)
        if @g.campaign? && idx==1
          pixel_ball(x+33,y+43,41,UI+4,{'ball'=>0xd85049,'great'=>0x4579b6,'ultra'=>0xb59742,'dusk'=>0x49856c}.fetch(bound))
        else
          icon(id,x+33,y+43,54,UI+4)
        end
        label(x+65,y+24,name,16,MUTE)
        label(x+65,y+58,n,22,WHITE,:left,UI+6,true)
        tag(x+113,y+58,idx==0 ? "Q" : "E",UI+6,MUTE,26)
        bar(x+12,y+78,112,3,1-(@g.item_at-@now)/1.65,GOLD) if @g.item_at>@now
      end
      pill(W-424,H-170,142,"TAB","换伙伴",:swap)
      pill(W-275,H-170,139,"T",@g.auto ? "自动出招" : "手动出招",:auto,@g.auto ? AQUA : WHITE)
      pill(W-129,H-170,105,@g.campaign? ? "↩" : "R","召回",:recall)
      if @g.attuned
        bond=@g.attuned=='greninja_ash'
        text=@g.pet.form ? @g.pet.name : bond ? '牵绊待命' : '超级进化'
        pill(W-586,H-170,152,bond ? '◆' : 'U',text,:transform,GOLD)
      end
      move_buttons
    end
    def move_buttons
      type=@g.pet.type
      col=TYPES[type][1]
      3.times do |slot|
        x=W-424+slot*136; y=H-124
        cd=@g.cooldown(slot)
        hot=button(slot,x,y,128,99)
        line=cd>0 ? EDGE : (hot ? WHITE : col)
        panel(x,y,128,99,PANEL,line)
        mark(:glow,x+43,y+35,75,60,col,UI+2,cd>0 ? 42 : 92)
        mark(type,x+44,y+34,35,37,col,UI+4,cd>0 ? 42 : 255)
        mark(:streak,x+19,y+34,25,22,col,UI+3,200) if slot==1 && cd==0
        mark(:ring,x+44,y+33,51,51,col,UI+3,195) if slot==2 && cd==0
        if cd>0
          label(x+43,y+32,format('%.1f',cd),22,WHITE,:center,UI+6,true)
          bar(x+12,y+90,104,3,1-cd/@g.move_cd(@g.pet.id,slot),col)
        end
        tag(x+99,y+28,["J","K","L"][slot],UI+5,line,28)
        label(x+64,y+72,@g.move_for(@g.pet,slot)[1],19,WHITE,:center,UI+8,true)
      end
    end
  end
end
