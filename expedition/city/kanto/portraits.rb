module Azure
  class Canvas
    Books=City::Stories
    def has_walker?(name)
      @present ||= {}
      return @present[name] if @present.key?(name)
      @present[name]=File.exist?("Graphics/Characters/#{name}.png")
    end
    def drawn(who,dir=0,step=0)
      @files[[who,dir,step]] ||= InkActor.new.draw(who,dir,step)
    end
    def monster_frame(id)
      id=id.to_s
      return aspect if id=='arceus'
      return (@files[:dada] ||= InkActor.new.dada) if id=='zarude'
      @files["frame/#{id}"] ||= begin
        b=Bitmap.new('Graphics/Battlers/'+id+'.png')
        w=b.width/2
        frame=Bitmap.new(w,w)
        frame.blt(0,0,b,Rect.new(0,0,w,w))
        b.dispose
        frame
      end
    end
    def mon_art(id,x,y,h,z)
      who=id==:copy ? 'meowth' : id
      b=monster_frame(who)
      put(b,x,y,h*b.width.to_f/b.height,h,z)
    end
    def story_portrait(who)
      if who==:lin
        portrait(:you)
      elsif InkActor::LOOK.key?(who)
        put(drawn(who),219,683,192,240,MENU+6)
      else
        mon_art(who,219,679,234,MENU+6)
      end
    end
    def person(who,u,v,h,z,dir=0,frame=0)
      if [:lin,:zhou].include?(who)
        name=who==:lin ? AVATARS[@g.avatar]+"_walk" : 'trchar111'
        h0=file("Graphics/Characters/"+name).height/4
        walker(name,dir,frame,u,v,h.to_f/h0,z)
      else
        body=drawn(who,dir,[0,1,0,-1][frame])
        put(body,u,v-h*0.46,h*0.8,h,z)
      end
    end
    def guest_size(a)
      factor=case a.id
      when 'trainer' then 2.26
      when 'gyarados','onix','venusaur','blastoise','dragonite' then 2.95
      when 'piplup','torchic','meowth' then 2.05
      else 2.45
      end
      @cell*factor
    end
    def guest_body(a,u,v,h,frame,z)
      if a.side==:trainer
        person(@g.role,u,v,h,z,a.dir,frame)
      else
        bob=Math.sin(a.walk*6).abs*@cell*0.12
        sprite=mon_art(a.id,u,v-h*0.38-bob,h,z)
        sprite.mirror=a.dir==2
        sprite
      end
    end
    def witnesses(x,y)
      g=@g
      list=Books::EXTRA.dig(g.script.key,g.n)
      return unless list
      dz=depth(y-1)
      list.each_with_index do |who,i|
        next if who==:red && g.script.key=='twin' && g.n==1 && (!g.event || @scene.page<4)
        next if who==:celebi && g.pet.id=='celebi'
        xx,yy=[[-4.6,-0.74],[4.6,-0.74],[-7.2,-0.21],[7.2,-0.21],[-2.92,0.13],[2.95,0.15]][i]
        u=sx(x+xx);v=sy(y+yy)
        next unless visible?(u,v,@cell*5)
        if InkActor::LOOK.key?(who) || [:zhou,:lin].include?(who)
          h=@cell*2.25
          mark(:disc,u,v,h*0.67,h*0.21,INK,943,125)
          person(who,u,v,h,dz+i,xx<0 ? 2 : 1)
        else
          h=@cell*(%i[palkia rayquaza giratina reshiram zekrom xerneas].include?(who) ? 4.45 : 2.37)
          mark(:disc,u,v,h*0.63,h*0.21,INK,943,125)
          mon_art(who,u,v-h*0.48+Math.sin(@clock*2+i)*2,h,dz+i).mirror=xx<0
        end
      end
    end
    def story_field
      g=@g
      return if g.battle_key
      pos=g.waypoint || [g.hero.x,g.hero.y]
      x,y=pos
      playable=@scene.mode==:play
      if playable
        guide_trail if g.hero.at(x,y)>2
        [[pos,GOLD],[g.pair,AQUA]].each do |xy,col|
          next unless xy
          scale=xy==pos && g.kind=='hold' ? 2.60 : 1.92
          u=sx(xy[0]);v=sy(xy[1])
          mark(:glow,u,v,3*@cell,2*@cell,col,846,175,0,true)
          mark(:field,u,v,@cell*scale,@cell*scale,col,847,147)
          mark(:ring,u,v,@cell*scale,@cell*scale,col,852,252)
        end
        button(:cue,sx(x)-@cell,sy(y)-@cell,2*@cell,2*@cell)
      end
      witnesses(x,y)
      npc=g.local_npc
      return if npc==g.role || (!g.waypoint && g.n>0)
      return if npc.to_s==g.pet.id && g.script.key!='1998'
      # Float a memory or a legendary above the destination. Offset the
      # foreground cast so players standing on the seal don't obscure them.
      tall=%i[arceus hooh giratina lugia palkia dialga rayquaza zekrom reshiram yveltal].include?(npc)
      human=InkActor::LOOK.key?(npc) || [:lin,:zhou].include?(npc)
      f=human ? 2.26 : (tall ? 5.35 : 3.38)
      v=sy(y-(tall ? 2.7 : 2.28));u=sx(x)
      if v<@cell*f+94 && sy(g.hero.y)<320
        u+=@cell*(g.pair ? -3 : 3)
        v=[v+@cell*2,@cell*f+91].max
      end
      h=@cell*f
      return unless visible?(u,v,h)
      dz=depth(y-1.69)
      mark(:disc,u,v,h*0.66,h*0.23,INK,949,120)
      if human
        person(npc,u,v,h,dz)
      else
        mark(:glow,u,v-h*0.45,1.4*h,h*1.35,GOLD,dz-1,82,0,true)
        mon_art(npc,u,v-h*0.46+2*Math.sin(@clock*2),h,dz)
      end
      if playable
        button(:cue,u-h*0.42,v-h,h*0.84,h)
        label(u,v-h-10,Books.who(npc),20,WHITE,:center,44030,true,true)
        if g.kind=='hold' && g.station && !g.lit
          p=g.charge/0.76
          mark(:ring,sx(x),sy(y),@cell*(5-3*p),@cell*(3.8-2*p),RED,870,190)
          [-1,0,1].each do |i|
            mark(:streak,sx(x+i*0.34),sy(y-5.2+3.8*p),@cell*1.44,13,WHITE,42988,250,90,true)
          end
        end
      end
    end
    def story_scene
      landscape
      z=UI
      box(0,0,W,67,NIGHT,z,238)
      mark(:gem,49,34,21,21,GOLD,z+2)
      label(76,33,@g.cue.place,21,GOLD,:left,z+4,true)
      label(760,33,@g.script.title,23,WHITE,:center,z+4,true)
      label(W-49,33,'Esc   暂存并离开',18,MUTE,:right,z+4)
      button(:pause,W-253,8,225,49)
    end
    def story_hud
      g=@g
      z=UI
      x=sy(g.hero.y)<280 && sx(g.hero.x)<473 ? 490 : 24
      panel(x,24,432,109,NIGHT,button(:cue,x,24,432,109) ? WHITE : EDGE,z)
      label(x+20,52,g.cue.place,18,GOLD,:left,z+6)
      label(x+414,52,"#{g.n+1} / #{g.script.cues.size}",16,MUTE,:right,z+6)
      mark(:arrow,x+35,91,28,26,AQUA,z+5,255,degrees(g.waypoint[0]-g.hero.x,g.waypoint[1]-g.hero.y))
      label(x+61,92,g.cue.goal,20,WHITE,:left,z+6,true)
      panel(x,140,311,82,INK,EDGE,z)
      icon(g.pet.id,x+49,173,72,z+1)
      label(x+94,161,Books.who(g.role).split(' · ')[0]+'   /   '+g.pet.name,17,WHITE,:left,z+6,true)
      bar(x+95,181,141,8,g.hero.hp.to_f/g.hero.max,GOLD)
      bar(x+95,202,141,8,g.pet.hp.to_f/g.pet.max,AQUA)
      label(x+285,184,g.hero.hp,16,GOLD,:right)
      label(x+285,205,g.pet.hp,16,AQUA,:right)
      pill(W-237,24,211,'C / ESC','暂存并离开',:pause,GOLD)
      if g.battle_key
        pill(24,H-76,157,'空格','闪避',:dodge)
        pill(190,H-76,169,'Q',"伤药 × #{g.potions}",:heal)
        pill(W-307,H-170,152,'T',g.auto ? '自动出招' : '手动出招',:auto,g.auto ? AQUA : WHITE)
        pill(W-148,H-170,124,'R','召回',:recall)
        move_buttons
        label(W/2,50,"交战    #{g.wave+1}  /  #{g.rounds}",23,GOLD,:center,z+5,true,true)
      elsif g.station && g.kind=='song'
        panel(443,H-134,554,106,NIGHT,GOLD)
        label(W/2,H-108,'按顺序轻点琴键',19,WHITE,:center)
        g.pattern.chars.each_with_index do |k,i|
          xx=W/2+(i-(g.pattern.size-1)*0.5)*73
          tag(xx,H-61,k,z+4,i<g.count ? AQUA : (i==g.count ? GOLD : MUTE),55)
          button('JKL'.index(k),xx-29,H-85,58,50)
        end
      else
        text=if g.lit
          '听见了'
        elsif !g.station
          "WASD 行走      H 或点这里走向金环     ·     #{g.hero.at(*g.waypoint).ceil} 格"
        else
          {'meet'=>'F   继续', 'fight'=>'F   开始交战     ·     J K L 出招',
           'cast'=>'J   伙伴出招     ·     R 召回', 'duo'=>'F   各守一环     ·     方向键也可移动伙伴',
           'hold'=>"站进金环挡三次      #{g.count} / 3     ·     Q 伤药"}[g.kind]
        end
        w=[228,text.length*18+80].max
        y=sy(g.hero.y)>H-97 ? H-233 : H-83
        hot=button(g.station ? :use : :cue,(W-w)/2,y,w,55)
        panel((W-w)/2,y,w,55,NIGHT,hot ? WHITE : (g.station ? GOLD : EDGE))
        label(W/2,y+27,text,20,WHITE,:center,z+6,true)
        bar((W-w)/2+14,y+46,w-28,4,g.charge/1.1,AQUA) if g.kind=='duo' && g.charge>0
      end
      if g.note && g.note_until>g.time
        panel(482,97,530,49,NIGHT,EDGE)
        label(W/2,121,g.note,18,WHITE,:center)
      end
    end
  end
end
