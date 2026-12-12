module Azure
  class Canvas
    PAPER=0xf7eed8
    NIGHT_INK=0x292b39
    SEAL=0xbb443e
    SET_LIGHT={
      'cold_rain_blue'=>[-17,-6,12], 'warm_amber'=>[12,5,-9], 'tape_green'=>[-10,3,-3],
      'rain_iron'=>[-13,-5,4], 'factory_copper'=>[8,-3,-12], 'shelter_lamps'=>[8,2,-8]
    }.freeze
    SET_CAST={
      'train_interior_night'=>[[:you,554,558,194],['pikachu',579,503,87],[:ame,849,498,165],[:kid,1037,492,124],[:he,1194,474,150]],
      'peridot_station_wreck'=>[[:you,517,519,173],['pikachu',628,514,101],[:julia,375,499,166],[:kid,939,493,127],[:ame,770,472,157]],
      'league_hall'=>[[:you,556,521,168],['partner',663,531,94],[:ame,836,485,163],[:cain,984,493,163]],
      'north_depot'=>[[:you,366,516,166],['partner',471,518,96],[:cain,623,484,163]],
      'moss_factory_exterior'=>[[:julia,364,492,157],[:flo,528,481,161],[:kid,662,491,125],[:you,898,522,166],['partner',1022,519,99]],
      'moss_factory_interior'=>[[:you,361,512,169],['partner',484,522,98],[:aster,819,501,169],[:eclipse,984,493,161],[:sirius,1095,445,141]],
      'electric_gym_shelter'=>[[:elder,168,403,123],[:clerk,300,402,120],[:luo,1162,408,118],[:guard,1272,403,125],
                               [:you,440,526,163],['partner',544,527,96],[:julia,829,478,169],[:kid,1040,497,126],[:flo,1110,479,152]]
    }.freeze
    PLATFORM_PLATES=%w[north_depot moss_factory_exterior moss_factory_interior electric_gym_shelter].freeze
    PRESSURE_POSES={'pull_up'=>[:julia,:greet], 'wrist'=>[:kid,:greet], 'hand'=>[:he,:greet], 'wink'=>[:kid,:greet],
      'throw_ball'=>[:julia,:toss], 'hot_water'=>[:kid,:mend], 'number_zero'=>[:kid,:command], 'erase'=>[:ame,:mend],
      'loose_pages'=>[:aster,:mend], 'punch'=>[:he,:mend], 'ticket_hand'=>[:he,:greet], 'yellow_coat'=>[:julia,:greet],
      'pipe'=>[:kid,:command], 'glass'=>[:kid,:command], 'heel'=>[:he,:walk], 'hands_up'=>[:julia,:greet],
      'roster'=>[:ame,:command], 'hush'=>[:cain,:mend], 'dry_coat'=>[:julia,:greet]}.freeze
    def cut_figure(role,x,y,height,heading,clip,phase,light,z,bank=0)
      human=role.is_a?(Symbol)
      id=human ? art_person(role) : role
      return if human && !@collection['people'].key?(id)
      key=human ? "trainer-#{id}" : id
      figure=@mesh_figures[[:cut,role]] ||= MeshFigure.new(MeshMotion.new(human))
      figure.last=@art_frame
      pose=figure.motion.update(@clock,heading,clip,phase,HOVER.include?(id))
      bmp,unit,l,t,bw,bh=mesh_surface(figure,key,id,human,height,figure.motion.yaw,figure.motion.bank+bank,pose,SUN[:hall])
      cx=x+(l+bw/2.0)*unit;cy=y+(t+bh/2.0)*unit
      mark(:disc,x,y+1,bw*unit*0.65,height*0.085,0x182333,z-3,115)
      rect=[0,0,bw,bh]
      [[-1,0],[1,0],[0,-1],[0,1]].each { |dx,dy| put(bmp,cx+dx,cy+dy,bw*unit,bh*unit,z-1,rect,0x1a1c2c) }
      sprite=put(bmp,cx,cy,bw*unit,bh*unit,z,rect)
      sprite.tone.set(*light,0)
      sprite
    end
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
      put(b,x,y-height/2,height,height,z,[62,80,66,64])
    end
    def night_stage(cut,shot)
      set=cut.fetch('map'); cue=shot.fetch('cue')
      age=@clock-@scene.changed_at
      progress=Motion.ease(age/([shot.fetch('seconds',1.0),0.1].max))
      if %w[derail black shout jump silence zero].include?(cue)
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
      bg={'train_interior_night'=>'arrival','peridot_station_wreck'=>'wreck-night'}[set]
      if (cell=PLATFORM_PLATES.index(set))
        b=file(CITY_ART+'service-platforms')
        w,h=b.width/2,b.height/2
        rect=[cell%2*w+1,cell/2*h+1,w-2,h-2]
        tall=W*h.to_f/w
      elsif bg
        b=file(CITY_ART+bg)
        rect=[0,0,b.width,bg=='arrival' ? b.height/2 : b.height]
        tall=800
      else
        b=paper(12)
        # Frame the adoption floor at foot level, below the hall's counter.
        rect=[b.width*0.23,b.height*0.32,b.width*0.54,b.height*0.58].map(&:round)
        tall=865
      end
      zoom=cue=='window_push' ? 1.20-0.20*progress : 1
      shift=cue=='falling_ticket' ? 2*Math.sin(age*36)*(1-progress) : 0
      put(b,W/2+shift,310,W*zoom,tall*zoom,1,rect)
      box(0,0,W,550,0x1e2645,3,set=='electric_gym_shelter' && @scene.script_id==:gym ? 81 : 26)
      light=SET_LIGHT.fetch(City::CUT_MAPS.fetch(set)['filter'])
      if set=='electric_gym_shelter'
        lit=@scene.script_id==:volt ? (cue=='lights_on' ? (1+age*6).to_i.clamp(1,5) : 5) : 0
        shelter_stage_lights(lit)
        light=[light[0]+lit*2,light[1]+lit,light[2]]
      end
      shots=cut.fetch('shots').map { |v| v['cue'] }
      i=shots.index(cue)
      SET_CAST.fetch(set).sort_by { |v| v[2] }.each do |role,x,y,h|
        if set=='train_interior_night'
          next if role==:ame && @scene.script_id==:night_message && i<shots.index('ame_walk')
          next if [:kid,:he].include?(role) && (@scene.script_id==:night_message || (@scene.script_id==:train && i<shots.index('lean_seat')))
        end
        next if role==:cain && set=='league_hall' && @scene.script_id==:hall
        next if role==:sirius && @scene.script_id!=:factory
        role=@g.pet.id if role=='partner'
        clip=:idle; phase=(@clock*0.72+x*0.038)%1
        yaw=x<710 ? 0.98 : -0.98
        bank=0.0; bump=Math.sin(progress*Math::PI)
        if set=='train_interior_night' && [:you,:kid].include?(role)
          clip=:sit
        elsif role==:you && cue=='wet_ears'
          clip=:kneel
        end
        if PRESSURE_POSES[cue] && role==PRESSURE_POSES[cue][0]
          clip=PRESSURE_POSES[cue][1];phase=progress
        elsif shot['who']==role.to_s && age<0.82
          clip=:greet;phase=[age/0.82,1].min
        end
        if (role==:ame && cue=='ame_walk') || (role==:cain && cue=='door_kick')
          x+=200*(1-progress);clip=:walk;phase=(age*1.9)%1
        elsif role==:sirius && cue=='rear_exit'
          x+=390*progress; y-=96*progress;clip=:run;phase=(age*2.3)%1
        elsif role=='pikachu'
          case cue
          when 'tail_phone'
            yaw=2.7;bank=0.22*bump;x+=20*bump;clip=:strike;phase=progress
          when 'wake','cheeks','wet_ears','echo_glass'
            clip=cue=='cheeks' ? :beam : :greet;phase=progress
            x-=cue=='wet_ears' ? 72*bump : 0
            y-=cue=='wet_ears' ? 77*bump : 0
          when 'track_ear'
            y+=16*[age*3,1].min;bank=-0.49*[age*3,1].min
            yaw=age<3 ? -0.6 : 1.46;clip=:hurt;phase=0.43
          end
        end
        z=100+y.to_i
        cut_figure(role,x,y,h,yaw,clip,phase,light,z,bank)
        if role=='pikachu' && %w[wake wet_ears cheeks track_ear].include?(cue)
          cut_bubble(x+29,y-h-23,{'wake'=>'💢','wet_ears'=>'♥','cheeks'=>'!','track_ear'=>'!'}[cue]) if cue!='track_ear' || age>=3
          5.times { |n| mark(:spark,x+12+Math.sin(15*age+n)*22,y-50+Math.cos(n*2+age*11)*17,8,16,GOLD,z+7) } if cue=='cheeks'
        end
        voltorb_sprite(x+13,y-40,54,z+7) if role==:kid && set=='moss_factory_exterior'
        cut_figure('nidorino',x+18,y-h*0.62,51,-1,:idle,phase,light,z+6) if role==:cain && cue=='door_kick'
      end
      cut_inserts(set,cue,age,progress)
      box(0,0,W,H,0x091a28,900,(1-progress)*235) if cue=='wet_ears'
      box(0,0,W,54,0x172333,950,228)
      label(56,28,'第一幕　零号夜车',20,PAPER,:left,952,true)
      label(W-56,28,City::CUT_MAPS.fetch(set)['name'],20,0xf2ce90,:right,952)
    end
    def cut_inserts(set,cue,age,t)
      if set=='train_interior_night' && %w[phone voice msg_food msg_photo wake tail_phone].include?(cue)
        on=cue!='tail_phone' || t<0.47
        panel(608,467,38,21,0x211f27,0x404854,794,255,4)
        box(614,471,24,11,on ? 0xabe3ef : 0x344052,796)
        crumbs=cue=='tail_phone' && t>0.48 ? [596-20*t,484-25*t] : [647,481]
        3.times { |i| box(crumbs[0]+4*i,crumbs[1]-i%2*3,5,7,0xc69d61,797) }
      end
      if %w[phone voice msg_food msg_photo wake tail_phone].include?(cue) && (cue!='tail_phone' || t<0.47)
        x=960;y=93
        panel(x,y,364,203,0x1b3242,0x8ba7a5,810,255,14)
        label(x+26,y+30,'林舟（弟弟）',22,PAPER,:left,814,true)
        39.times do |i|
          wave=5+25*(0.15+(Math.sin(i*2.38+@clock*4)*Math.cos(i*0.43))**2)
          box(x+30+i*7,y+89-wave/2,4,wave,0x7ce0c3,815)
        end
        label(x+25,y+156,cue=='msg_photo' ? '拍张徽章照！' : '泉州　　家庭语音',18,0xc8e8dc,:left,817)
      elsif %w[falling_ticket ticket_back crease punch ticket_hand the_river].include?(cue)
        small=cue=='falling_ticket'
        x=small ? 771+Math.sin(t*7)*24 : 912;y=small ? 94+286*t : 103
        panel(x,y,small ? 108 : 356,small ? 49 : 171,0xecd8a3,0x635449,810,255,5)
        unless small
          label(x+24,y+29,'跨海铁路　家属乘车凭证',19,NIGHT_INK,:left,815,true)
          box(x+18,y+52,320,2,0x796957,815)
          label(x+27,y+100,(cue=='ticket_back' || cue=='crease') ? '姓名　沈禾' : '家属联　　０号线',27,NIGHT_INK,:left,815,true)
          9.times { |i| box(x+237,y+5+i*16,2,8,0x9d8964,816) }
        end
      elsif set=='north_depot'
        x=805;y=181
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
        x=905;y=94
        panel(x,y,341,172,0xe5dac2,0x776b65,810,255,4)
        label(x+22,y+30,cue=='addresses' || cue=='loose_pages' ? '临时站台票 · 十二张' : cue=='number_zero' ? '阿满的拓片' : '乘客签收记录',20,NIGHT_INK,:left,815,true)
        3.times { |i| box(x+22,y+54+29*i,292,1,0xa89b89,814) }
        label(x+38,y+92,cue=='number_zero' ? '０' : '沈禾　　　阿满',cue=='number_zero' ? 52 : 23,0x585361,:left,818,true) unless cue=='not_listed' || (cue=='erase' && t>0.78)
      elsif cue=='badge'
        mark(:gem,1050,203,89,113,0x633e38,810)
        mark(:gem,1050,200,74,96,GOLD,811);mark(:electric,1050,200,48,58,0x704343,812)
      end
    end
  end
end
