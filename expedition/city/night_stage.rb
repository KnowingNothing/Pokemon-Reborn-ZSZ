module Azure
  class Canvas
    PAPER=0xf7eed8
    NIGHT_INK=0x292b39
    SEAL=0xbb443e
    SET_LIGHT={
      'cold_rain_blue'=>[-17,-6,12], 'warm_amber'=>[12,5,-9], 'tape_green'=>[-10,3,-3],
      'rain_iron'=>[-13,-5,4], 'factory_copper'=>[8,-3,-12], 'shelter_lamps'=>[8,2,-8]
    }.freeze
    PLATFORM_PLATES=%w[north_depot moss_factory_exterior moss_factory_interior electric_gym_shelter].freeze
    def cut_bubble(x,y,text,color=SEAL)
      panel(x-20,y-17,40,33,PAPER,NIGHT_INK,850,255,8)
      label(x,y,text,22,color,:center,852,true)
      box(x-5,y+16,6,5,NIGHT_INK,851)
    end
    def shelter_strips
      lit=@g.gym_lights
      5.times do |row|
        10.times do |col|
          x,y=City.position(11,119+col*53,85+row*13)
          xx=sx(x);yy=sy(y)
          next unless visible?(xx,yy,28)
          hot=row<lit
          box(xx-11,yy-2,22,4,hot ? 0xffe6a5 : 0x483e49,610)
          mark(:glow,xx,yy,52,22,0xffbc6c,611,96,0,true) if hot
        end
      end
      box(0,0,W,H,0x131b39,44300,(5-lit)*9)
    end
    def shelter_stage_lights(lit)
      [80,W-381].each do |side|
        5.times do |row|
          y=77+row*17
          box(side,y+3,301,2,0x35333c,5)
          6.times do |col|
            x=side+17+col*52
            box(x-9,y-2,19,9,NIGHT_INK,6)
            next unless row<lit
            mark(:glow,x,y+2,63,27,0xf3b06a,7,115,0,true)
            box(x-7,y,15,4,0xffe4a8,8)
          end
        end
      end
      box(0,0,W,540,0xffcf86,9,lit*4)
    end
    def voltorb_sprite(x,y,height,z)
      b=file('Graphics/Battlers/voltorb')
      # Reborn's local battler sheet is divided into four regular columns.
      contact_shadow(x,y,height,height,956)
      put(b,x,y-height/2,height,height,z,[62,80,66,64])
    end
    TRAVELERS={zhou:2,kid:3,he:4,ame:5,julia:6,cain:7}.freeze
    STAGE_CROPS={aster:[0,0,608,604],eclipse:[0,0,614,622],
                 sirius:[0,0,614,614],flo:[0,0,610,634]}.freeze
    # Blocking by beat, including silent gestures and both sides of a cut.
    # The role on the left is closest to the camera for solo inserts.
    STAGE_ROLES={
      night_message:[:you],train:[:you,:ame],brake:[:kid,:he],
      crash:[:julia,:ame],wreck:[:you,:kid],hall:[:you,:ame],cain:[:ame,:cain],
      cain_after:[:you,:cain],depot:[:cain],fern:[:kid,:julia],
      breaker:[:you],factory:[:aster,:eclipse],ledger:[:aster,:you],
      gym:[:you,:julia],volt:[:kid,:julia]
    }.freeze
    STAGE_CUTS={
      msg_food:[:you,:zhou],msg_photo:[:you,:zhou],ame_walk:[:you,:ame],crumbs:[:you,:ame],badges:[:you,:ame],
      lean_seat:[:kid,:he],ticket_protest:[:kid,:he],punch:[:kid,:he],of_course:[:kid,:he],
      ticket_hand:[:kid,:he],wink:[:kid,:he],watch_this:[:kid,:he],glass:[:kid,:he],heel:[:kid,:he],
      wet_ears:[:you],pull_up:[:you,:julia],liar:[:kid,:ame],pipe:[:kid],free:[],
      yellow_coat:[:kid,:julia],shelter_pets:[:ame],hot_water:[:kid],
      old_line:[:kid,:flo],dry_coat:[:kid,:julia]
    }.freeze
    def traveler_rect(who)
      i=[:you,:lin].include?(who) ? (AVATARS[@g.avatar].start_with?('girl') ? 1 : 0) : TRAVELERS[who]
      [i%4*400,i/4*400,400,400] if i
    end

    def stage_backdrop(set,zoom,shake)
      if (cell=PLATFORM_PLATES.index(set))
        b=file(CITY_ART+'service-platforms')
        w=b.width/2;h=b.height/2
        rect=[cell%2*w+2,cell/2*h+2,w-4,h-4]
      elsif set=='train_interior_night'
        b=file(CITY_ART+'arrival')
        rect=[0,0,b.width,b.height/2-2]
      elsif set=='peridot_station_wreck'
        b=file(CITY_ART+'wreck-night')
        rect=[0,0,b.width,b.height]
      else
        b=paper(12)
        rect=[0,0,b.width,b.height]
      end
      # Cover the full screen at the source's aspect ratio, even behind the
      # dialogue panel. Rain is anchored to the moving window, not the HUD.
      fit=[W.to_f/rect[2],H.to_f/rect[3]].max*zoom
      w=rect[2]*fit;h=rect[3]*fit
      x=W/2+shake;y=H/2+shake*0.28
      put(b,x,y,w,h,1,rect)
      if set=='train_interior_night'
        58.times do |i|
          phase=(@clock*(0.47+0.031*(i%17))+i*0.387)%1
          fx=0.149+0.329*((i*0.61803)%1)-phase*0.037
          fy=0.26*fx+0.109+phase*(0.482-fx*0.36)
          u=x+(fx-0.5)*w;v=y+(fy-0.5)*h
          alpha=(90+14*(i%6))*Math.sin(phase*Math::PI)
          mark(:streak,u,v,18+i%5*4,5,0xc0e6ff,2,alpha,-103,true)
          mark(:disc,u-1,v+5,2,4,0xdeedff,2,alpha)
        end
      end
      box(0,0,W,H,0x101a34,3,set=='electric_gym_shelter' && @scene.script_id==:gym ? 78 : 22)
      put(file('Expedition/art/media/vignette'),W/2,H/2,W,H,4,nil,0x081025,131)
    end

    def stage_portrait(role,x,base,light,active,age,alpha=255)
      rect=traveler_rect(role)
      if rect
        b=file(CITY_ART+'travelers')
      else
        b=art_file("people/#{role}-stage")
        rect=STAGE_CROPS.fetch(role)
      end
      size={kid:379,zhou:409}.fetch(role,446)
      # Pivot at the lower crop so breathing and speaking never open a gap.
      pulse=active ? Math.sin([age*5.1,Math::PI].min)**2 : 0
      h=size+3*Math.sin(@clock*2.3+x*0.02)+7*pulse
      w=h*rect[2]/rect[3]
      z=active ? 87 : 71
      mark(:glow,x,base-h*0.48,w*1.52,h*1.4,0xffe4a5,z-1,alpha*0.23,0,true) if active
      image=put(b,x,base-h/2+5,w,h,z,rect,nil,alpha)
      exposure=active ? 6 : -38
      image.tone.set(*light.map { |v| v+exposure },active ? 0 : 29)
    end

    def night_stage(cut,shot)
      set=cut.fetch('map');cue=shot.fetch('cue')
      age=@clock-@scene.changed_at
      progress=Motion.ease(age/[shot.fetch('seconds',1.0),0.1].max)
      if %w[black shout jump silence zero].include?(cue)
        box(0,0,W,H,0x090b13,1)
        return
      end
      if cue=='act_title'
        box(0,0,W,H,0x152336,1)
        box(W/2-126,347,252,2,0xc49e69,6)
        label(W/2,414,'第一幕 · 零号夜车 完',49,PAPER,:center,8,true)
        label(W/2,507,'第二幕　根下的十三人',22,0xc9ba98,:center,8)
        return
      end
      impact={'falling_ticket'=>4,'tail_phone'=>5,'hull'=>7,'derail'=>22,'door_kick'=>11,
              'throw_ball'=>6,'rear_exit'=>7,'lights_on'=>6}.fetch(cue,0)
      shake=impact*Math.sin(age*67)*(1-Motion.ease(age*1.8))
      zoom=cue=='window_push' ? 1.01+0.09*progress : 1.01+shake.abs/300.0
      stage_backdrop(set,zoom,shake)
      light=SET_LIGHT.fetch(City::CUT_MAPS.fetch(set)['filter'])
      if set=='electric_gym_shelter'
        lit=@scene.script_id==:volt ? (cue=='lights_on' ? (1+age*6).to_i.clamp(1,5) : 5) : 0
        shelter_stage_lights(lit)
        light=[light[0]+lit*2,light[1]+lit,light[2]]
      end
      caption=shot['kind'] && !@scene.choice_open
      base=caption ? 637 : 551
      speaker=shot['who']&.to_sym
      roles=STAGE_CUTS.fetch(cue.to_sym) { STAGE_ROLES.fetch(@scene.script_id) }
      if cue=='rear_exit' && progress<0.86
        stage_portrait(:sirius,W/2+220*progress,base,light,false,age,255*(1-progress/0.86))
      end
      unless @scene.choice_open && cut['choice_ui']=='adoption'
        roles.each_with_index do |role,i|
          right=i==1
          x=right ? 1126 : 309
          if @scene.choice_open
            next unless role==(roles.include?(speaker) ? speaker : roles.first)
            x=300
          end
          x+=150*(1-progress) if (role==:ame && cue=='ame_walk') || (role==:cain && cue=='door_kick')
          active=role==speaker || !roles.include?(speaker)
          stage_portrait(role,x+shake*0.6,base,light,active,age)
        end
      end
      box(0,base,W,H-base,0x101c2c,105,255) if caption
      cut_inserts(set,cue,age,progress)
      box(0,0,W,H,0xfff4bf,900,142*Math.sin(progress*Math::PI)**6) if cue=='cheeks'
      box(0,0,W,H,0x091a28,900,(1-progress)*235) if cue=='wet_ears'
      box(0,0,W,H,0x090b13,900,255*Motion.ease(age*2.5)) if cue=='derail'
      box(0,0,W,54,0x172333,950,228)
      label(56,28,'第一幕　零号夜车',20,PAPER,:left,952,true)
      label(W-56,28,City::CUT_MAPS.fetch(set)['name'],20,0xf2ce90,:right,952)
    end
    def cut_inserts(set,cue,age,t)
      if %w[phone voice msg_food msg_photo wake tail_phone].include?(cue) && (cue!='tail_phone' || t<0.47)
        x=538;y=166
        panel(x,y,364,203,0x1b3242,0x8ba7a5,810,255,14)
        label(x+26,y+30,'林舟（弟弟）',22,PAPER,:left,814,true)
        39.times do |i|
          wave=5+25*(0.15+(Math.sin(i*2.38+@clock*4)*Math.cos(i*0.43))**2)
          box(x+30+i*7,y+89-wave/2,4,wave,0x7ce0c3,815)
        end
        label(x+25,y+156,cue=='msg_photo' ? '拍张徽章照！' : '泉州　　家庭语音',18,0xc8e8dc,:left,817)
      elsif %w[falling_ticket ticket_back crease punch ticket_hand the_river].include?(cue)
        small=cue=='falling_ticket'
        x=small ? 710+Math.sin(t*7)*24 : 542;y=small ? 94+286*t : 103
        panel(x,y,small ? 108 : 356,small ? 49 : 171,0xecd8a3,0x635449,810,255,5)
        unless small
          label(x+24,y+29,'跨海铁路　家属乘车凭证',19,NIGHT_INK,:left,815,true)
          box(x+18,y+52,320,2,0x796957,815)
          label(x+27,y+100,(cue=='ticket_back' || cue=='crease') ? '姓名　沈禾' : '家属联　　０号线',27,NIGHT_INK,:left,815,true)
          9.times { |i| box(x+237,y+5+i*16,2,8,0x9d8964,816) }
        end
      elsif set=='north_depot'
        x=764;y=181
        panel(x,y,482,200,0x374743,0xb4b8a3,810,250,7)
        2.times do |i|
          u=x+28+i*228
          panel(u,y+18,190,83,0xdfd99f,0x323436,813,255,4)
          angle=-58+45*Math.sin(@clock*(i.zero? ? 6 : 9))
          mark(:arrow,u+99,y+62,44,12,NIGHT_INK,818,255,angle+90)
          label(u+13,y+37,i.zero? ? '底带' : '实时',17,NIGHT_INK,:left,818,true)
          2.times { |n| mark(:compass,u+33+n*65,y+140,42,42,0xa6ada1,816,255,@clock*67*(i+1)) }
        end
        turned=!%w[hush left_tape listen_right knob].include?(cue)
        mark(:disc,x+418,y+145,48,48,0x202732,819)
        mark(:arrow,x+418,y+145,27,13,0xedce91,820,255,turned ? 42 : 140)
        button(:knob,x+377,y+105,84,78) if cue=='knob'
      elsif %w[roster not_listed erase warrant loose_pages addresses number_zero].include?(cue)
        x=550;y=133
        panel(x,y,341,172,0xe5dac2,0x776b65,810,255,4)
        label(x+22,y+30,cue=='addresses' || cue=='loose_pages' ? '临时站台票 · 十二张' : cue=='number_zero' ? '阿满的拓片' : '乘客签收记录',20,NIGHT_INK,:left,815,true)
        3.times { |i| box(x+22,y+54+29*i,292,1,0xa89b89,814) }
        label(x+38,y+92,cue=='number_zero' ? '０' : '沈禾　　　阿满',cue=='number_zero' ? 52 : 23,0x585361,:left,818,true) unless cue=='not_listed' || (cue=='erase' && t>0.78)
      elsif cue=='badge'
        mark(:gem,716,230,89,113,0x633e38,810)
        mark(:gem,716,227,74,96,GOLD,811);mark(:electric,716,227,48,58,0x704343,812)
      end
    end
  end
end
