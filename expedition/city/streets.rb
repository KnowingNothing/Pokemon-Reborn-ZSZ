module Azure
  class Canvas
    WINDOWS=[0x57939a,0x544796,0xe39d76,0x349078,0xe2bdd9,0xb1bee6,0x164277]
    CITY_ART='Expedition/city/art/'
    def pulse_sprite(x,y,z)
      return unless visible?(x,y,@cell*4)
      h=field_height('tangrowth_pulse',at:world_point(x,y))
      mark(:glow,x,y-h*0.4,h*1.6,h*1.6,0xc464fc,z-2,107,0,true)
      field_art('tangrowth_pulse',false,0,nil,x,y,h,z)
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
      @people=[]
      @g.targets.each do |key|
        x,y=@g.location(key)
        next unless City.area(x,y)==@g.zone && visible?(sx(x),sy(y),@cell*4.2)
        a=City::BEATS[key][2]
        body=@g.field_cast[[:contact,key]]
        if body
          @people << [body.x,body.y,a,key,body]
        elsif !City::CAST.fetch(a)[1] && key!=:relay
          @people << [x,y,a,key,nil]
        end
        next unless key==@g.step
        (City::COCAST[key] || []).each_with_index do |other,j|
          extra=@g.field_cast[[:support,key,j]]
          @people<<[extra.x,extra.y,other,nil,extra] if extra
        end
      end
      if (a=@g.escort)
        @people<<[a.x,a.y,:luo,nil,a]
      end
      @actors<<@g.ally if @g.ally
    end
    def citizen(x,y,idx,dir,frame,clip=nil,mark=nil)
      u,v=sx(x),sy(y)
      @citizen_mark=mark
      walker(format("trchar%03d",idx),dir,frame,u,v,map_metre,depth(y)+2,255,clip)
    ensure
      @citizen_mark=nil
    end
    def draw_people
      @people.each do |x,y,a,key,body|
        n=City::CAST.fetch(a)
        important=key && (@g.current==key || @g.step==key)
        if n[1]
          clip,frame,face=body.atlas_pose(@g.time)
          if speaking?(a)
            clip=:greet;frame=greeting_frame(@clock-@scene.changed_at)
          end
          citizen(x,y,n[1],face,frame,clip)
        end
        next unless @scene.mode==:play && !@g.battle? && key
        if a==:aspect
          silhouette_button([:visit,key,[x,y+0.18]],@altar_sprite) if @altar_sprite
          next
        end
        if !City::PADS.key?(key)
          button([:visit,key,body ? [x,y] : @g.location(key)],sx(x)-29,sy(y)-100,58,103)
        end
        tint=important ? GOLD : (City::BEATS[key][0]==8 ? AQUA : WHITE)
        yy=[sy(y)-90*@g.zoom,39].max
        mark(:gem,sx(x),yy-23+3*Math.sin(@clock*3),20,20,tint,44996) if important || tint==AQUA
        label(sx(x),yy,n[0],18,tint,:center,44998,true,true) if important || @g.hero.at(x,y)<5
      end
    end

    def dock_rescue
      pup=@g.field_cast[:quay_pup]
      return unless pup
      x,y=pup.x,pup.y
      drift=0
      if @scene.mode==:dialogue && @scene.script_id==:quay && @scene.page==5
        # Input is paused during the rescue. The boat docks on its playable mark.
        drift=1-Motion.ease((@clock-@scene.changed_at)*1.1)
        x-=drift;y+=4.75*drift
      end
      mark(:disc,sx(x),sy(y),68,30,0x967049,510)
      walker("pkmn_popplio",2,0,sx(x),sy(y),map_metre,depth(y)+5)
      if (a=@g.field_cast[:quay_grimer])
        walker("pkmn_grimer",1,0,sx(a.x-drift),sy(a.y+4.75*drift),map_metre,depth(a.y+4.75*drift))
      end
    end
    def guide_trail
      goal=@g.waypoint
      @g.guide_route(goal,16).each_with_index do |(x,y),i|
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
    def paper(z)
      @areas[z]=@areas.delete(z) || Bitmap.new("Expedition/city/atlas/#{z}.png")
    end
    # Each area has its own 32 px tileset. Batch the grid into one cached
    # texture on first entry, avoiding both per-frame tile uploads and seams
    # while zooming. Houses, trees and fence rails are always drawn separately.
    def tile_floor(z,w,h)
      key=[:floor,z]
      old=@areas.delete(key)
      return @areas[key]=old if old
      cells=@facades.fetch(z.to_s).fetch('cells')
      sheet=Bitmap.new("Expedition/streets/tiles/#{z}.png")
      stride=sheet.width*4
      columns=sheet.width/32
      rgba=sheet.raw_data
      sheet.dispose
      pixels=String.new(capacity:w*h*32*32*4,encoding:Encoding::BINARY)
      cells.each do |row|
        offsets=row.map { |id| (id/columns)*stride*32+(id%columns)*128 }
        32.times do |line|
          offsets.each { |offset| pixels<<rgba.byteslice(offset+stride*line,128) }
        end
      end
      floor=Bitmap.new(w*32,h*32)
      floor.raw_data=pixels
      @areas[key]=floor
    end
    def draw_district
      z=@g.zone
      w,h=City.size(z)
      x,y=City.origin(z)
      # Keep the HUD clear of the player at the extreme edges. Never reveal
      # the next room in the packed simulation grid.
      @vx=w*@cell<W ? x+w*0.5 : @vx.clamp(x+W*0.5/@cell,x+w-W*0.5/@cell)
      # Allow room below only when the dialogue would cover the cast.
      lo=y+H*@anchor/@cell
      margin=@scene.mode==:dialogue ? [H-472-(y+h-@g.hero.y)*@cell,0].max : 0
      hi=y+h-(H*(1-@anchor)-margin)/@cell
      @vy=@vy.clamp(lo,[hi,lo].max)
      box(0,0,W,H,0x111a2a,0)
      @facades ||= JSON.parse(File.binread('Expedition/streets/front/index.json'))
      ground=City::TILE_ZONES.include?(z) ? tile_floor(z,w,h) : paper(z)
      plate=put(ground,sx(x+w*0.5),sy(y+h*0.5),w*@cell,h*@cell,1)
      if z==0 || z==11
        put(file(CITY_ART+"fixture-#{z}"),sx(x+w*0.5),sy(y+h*0.5),w*@cell,h*@cell,2)
      end
      if @sun==SUN[:shrine]
        box(0,0,W,H,0x102652,10,38)
        [@g.hero,@g.pet].each do |a|
          mark(:glow,sx(a.x),sy(a.y),@cell*3.8,@cell*1.35,0x98ddff,704,96+16*Math.cos(@clock*2),0,true)
        end
      end
      street_houses
      atlas=@facades[z.to_s]
      return unless atlas
      kx,ky=atlas.fetch('scale')
      scale=City.scale(z).to_f
      dx=@cell/(scale*kx); dy=@cell/(scale*ky)
      @front_sheets ||= {}
      sheet=@front_sheets[z]=@front_sheets.delete(z) || Bitmap.new("Expedition/streets/front/#{z}.png")
      @front_sheets.shift.last.dispose while @front_sheets.size>3
      atlas.fetch('pieces').each do |base,left,top,px,py,pw,ph|
        u=sx(x)+left*dx;v=sy(y)+top*dy;sw=pw*dx;sh=ph*dy
        next if u>=W || u+sw<=0 || v>=H || v+sh<=0
        patch=put(sheet,u+sw*0.5,v+sh*0.5,sw,sh,depth(y+base/scale),[px,py,pw,ph])
        # Align to the original plate. Centring odd-width atlas strips would
        # introduce half-pixel steps precisely where they cross an actor.
        patch.ox=patch.oy=0
        patch.x=(plate.x+(left-plate.ox)*plate.zoom_x).round
        patch.y=(plate.y+(top-plate.oy)*plate.zoom_y).round
        patch.tone.set(-19,-14,-2,0) if @sun==SUN[:shrine]
        @cover<<patch
      end
    end
    def streets
      return story_field if @scene.reel?
      z=@g.zone
      shelter_strips if z==11
      if z==31
        @facades.fetch('31').fetch('lights').each do |i,j,color|
          x,y=City.position(31,i,j)
          next unless visible?(sx(x),sy(y),@cell*5)
          a=112+18*Math.sin(@clock*1.8+i)
          mark(:glow,sx(x),sy(y)-@cell,8*@cell,7*@cell,color,736,a,0,true)
          mark(:glow,sx(x),sy(y),4*@cell,1.2*@cell,color,737,a,0,true)
        end
      end
      @g.trail_caches.each do |(x,y),kind,title,_|
        next unless visible?(sx(x),sy(y),70)
        color=kind=='stone' ? 0x85ebfd : GOLD
        mark(:glow,sx(x),sy(y)-9,76,42,color,880,161,0,true)
        pixel_ball(sx(x),sy(y)-10,20,depth(y)+2)
        mark(:spark,sx(x)+11,sy(y)-24,17,23,WHITE,depth(y)+3,165+82*Math.sin(@clock*3),0,true)
        placard(x,y,title,color,[:visit,:trail_cache,[x,y]]) if @g.hero.at(x,y).between?(1.9,5.8)
      end
      @g.city_parcels.each do |key|
        xy=@g.parcel_location(key)
        next unless xy
        x,y=xy;next unless visible?(sx(x),sy(y),40)
        pixel_ball(sx(x),sy(y)-11,20,depth(y)+3)
        cut_bubble(sx(x),sy(y)-56,'?',NIGHT_INK) if @g.hero.at(x,y)<2.3
      end
      city_population
      tide_scene if @g.abroad?
      draw_people
      if @g.ally
        if @g.ally.id=='voltorb'
          voltorb_sprite(sx(@g.ally.x),sy(@g.ally.y),map_metre*0.72,depth(@g.ally.y))
        else
          creature(@g.ally)
        end
        mark(:gem,sx(@g.ally.x),sy(@g.ally.y)-89*@g.zoom,15,15,AQUA,44990)
      end
      warning(@g.surge) if @g.surge
      if z==3
        if (a=@g.field_cast[:park])
          if a.id=='tangrowth_pulse'
            pulse_sprite(sx(a.x),sy(a.y),depth(a.y))
          else
            walker("pkmn_tangrowth",a.dir,0,sx(a.x),sy(a.y),map_metre,depth(a.y))
          end
        end
        unless @g.done?(:uplink)
          x,y=City::Grid::ROOTS[1]
          put(file(CITY_ART+'cityprop'),sx(x+0.47),sy(y)-22,@cell*2.5,@cell*3.2,depth(y+1),[10,636,296,256])
        end
      end
      if z==4 && [:quay,:radio].include?(@g.step)
        dock_rescue
      end
      if @g.done?(:home)
        a=@g.record['broadcast']==0
        x,y=City::POINT[a ? :bench : :shelter]
        placard(x,y-2,a ? '零号候车室' : '夜间候车室',GOLD) if z==City.area(x,y)
      end
      City::DETAIL[z].each { |u,v,k| ambiance(u,v,k) if visible?(sx(u),sy(v),175) }
      discoveries
      return unless @scene.mode==:play && !@g.battle?
      if @g.walking
        x,y=@g.walking.last
        mark(:target,sx(x),sy(y),61,39,AQUA,895,230,@clock*18)
      end
      guide_trail if @g.guided && !@g.free?
      pad_lights if City::PADS[@g.step] && @g.hero.at(*@g.location(@g.step))<14
      @g.routes.each do |dest,(x,y)|
        d=@g.hero.at(x,y)
        next if d>11 || (dest==8 && @g.step==:arch)
        col=@g.barrier(z,dest) ? MUTE : (@g.guided && @g.next_exit==dest ? GOLD : AQUA)
        mark(:glow,sx(x),sy(y),134,67,col,420,180,0,true)
        mark(:ring,sx(x),sy(y),65,34,WHITE,421,220)
        mark(:gem,sx(x),sy(y),18,13,col,422)
        action=[:visit,dest,[x,y]]
        placard(x,y,@g.entry_name(dest),col,action) if d>2.25
        button(action,sx(x)-35,sy(y)-25,70,43)
      end
    end
    def tide_scene
      if @g.zone==17
        if @g.done?(:verdict)
          a=@g.field_cast.fetch(:tide_family)
          citizen(a.x,a.y,111,a.dir,0)
        end
      else
        x,y=altar_mark
        z=depth(City::POINT[:verdict][1])
        h=field_height('arceus',at:[x,y],placement: :altar)
        mark(:ring,sx(x),sy(y)-h*0.25,h*0.93,h*0.80,GOLD,z-4,170,-@clock*8,true)
        mark(:glow,sx(x),sy(y)-h*0.42,h*1.40,h*1.36,GOLD,z-3,136,0,true)
        dir=Actor.facing(@g.hero.x-x,@g.hero.y-y)
        @altar_sprite=field_mon('arceus',sx(x),sy(y),z,dir,:altar,heading:Math.atan2(@g.hero.x-x,@g.hero.y-y))
        if @g.second_voice?
          voice=@g.field_cast.fetch(:moon_voice)
          x,y=voice.x,voice.y
          walker(AVATARS[@g.avatar]+'_walk',2,0,sx(x),sy(y),map_metre,depth(y))
          [:sun,:pawprint].each do |k|
            x,y=City::POINT[k]
            c=k==:sun ? GOLD : AQUA
            mark(:disc,sx(x),sy(y),92,78,INK,700,226)
            mark(:ring,sx(x),sy(y),85,71,c,850)
            label(sx(x),sy(y)+48,k==:sun ? '林舟' : '伙伴',19,c,:center,44006,true,true)
          end
        elsif !@g.done?(:verdict)
          a=@g.field_cast.fetch(:tide_family)
          citizen(a.x,a.y,111,2,0)
        end
      end
    end
    def placard(x,y,text,color,action=nil)
      length=32+text.size*19
      u=sx(x).clamp(12+length/2,W-12-length/2);v=(sy(y)-77).clamp(25,H-25)
      # Lift a door sign clear of a companion waiting between the gateposts.
      # Use standing silhouettes so idle animation can't shake the sign.
      party_bounds.each do |left,top,right,bottom|
        if u+length*0.5>left-8 && u-length*0.5<right+8 && v+34>top-5 && v<bottom+10
          v=[top-44,8].max
        end
      end
      panel(u-length/2,v,length,34,INK,color,45001,229,9)
      label(u,v+17,text,18,color,:center,45002)
      button(action,u-length/2,v,length,34) if action
    end
    def discoveries
      @g.sites.each do |id|
        x,y=City::POINT[id]
        u,v=sx(x),sy(y);h=@g.hero.at(x,y)
        next unless visible?(u,v,95)
        a=City::CAST[City::SITES[id][1]][1]
        special=City::ASPECTS[id]
        body=@g.field_cast[[:site,id]]
        name=@g.site_visitor(id)
        if body
          u,v=sx(body.x),sy(body.y)
          clip,frame,dir=body.atlas_pose(@g.time)
          if name
            walker("pkmn_"+name,dir,frame,u,v,map_metre,depth(body.y),255,clip)
          else
            citizen(body.x,body.y,a,dir,frame,clip)
          end
        elsif special
          col=TYPES[special][1]
          glow=@g.activated?(id) ? 222 : 99+46*Math.sin(@clock*3)
          mark(:field,u,v-11,102,93,col,860,glow)
          mark(:disc,u,v-18,50,50,NIGHT,861,210)
          mark(:ring,u,v-18,54,54,col,862)
          mark(special,u,v-18,35,35,col,865)
        end
        next if @scene.mode!=:play || @g.battle? || h>9.5
        button([:visit,@g.landmark_id(id),body ? [body.x,body.y] : [x,y]],u-30,v-90,60,98)
        y0=[v-((a || name) ? 84 : 36)*@g.zoom,49].max
        found=@g.done?(@g.landmark_id(id)) && (!special || @g.activated?(id))
        col=found ? AQUA : 0xffe5a6
        k=0.7+Math.cos(@clock*3.7+x)*0.3
        mark(:glow,u,y0,91,86,col,44031,193*k,0,true)
        mark(:spark,u,y0,25,29,WHITE,44032,250*k)
        if h<4.4
          label(u,y0-25,found ? City::SITES[id][0] : '调查',17,col,:center,44035,true,true)
        end
        if !found && h.between?(3.0,6.6)
          b=@g.pet;xx=sx(b.x);yy=sy(b.y)-79
          mark(:disc,xx,yy,34,34,INK,44051)
          label(xx,yy,'!',22,GOLD,:center,44052,true)
        end
      end
    end
    def ambiance(x,y,key)
      u,v=sx(x),sy(y)
      h=@cell
      t=@clock+x*9.6+y
      case key
      when 'water','waterfall'
        12.times do |i|
          a=(i*1.917+t*(key=='water' ? 0.43 : 1.14))%1
          dx=(i*527%83-42)*0.012*h
          if key=='water'
            mark(:spark,u+dx*2.8,v+Math.sin(i*5)*h,8,10,WHITE,42,180*Math.sin(Math::PI*a),0,true)
          else
            mark(:streak,u+dx,v+a*h*2,46,9,AQUA,42,118,90,true)
          end
        end
      when 'blossom','gold'
        15.times do |i|
          age=(t*0.19+0.3189*i)%1
          a=(age*1.64+Math.sin(i+t*1.4)*0.47+3.46*Math.sin(i*30))*h
          mark(:petal,u+a,v+h*(4*age-0.7),11,8,key=='gold' ? GOLD : 0xffabd8,44810,
               196*Math.sin(Math::PI*age),i*52+t*108)
        end
      when 'smoke'
        12.times do |i|
          f=(t*0.22+i*0.194)%1
          d=h*(0.64+f*2.1)
          mark(:glow,u+h*(f*f*1.87+0.25*Math.sin(i+t)),v-h*f*5,d,d,0xc5c3cf,39,112*(1-f))
        end
      when 'beam','spark','lamps','reactor','furnace','wheel'
        return if key=='reactor' && @g.zone==3 && @g.done?(:uplink)
        return if key=='furnace' && !@g.done?(:light_done)
        color=key=='reactor' ? (@g.zone==3 ? 0xe17cff : AQUA) : GOLD
        color=RED if key=='spark' && !@g.morning?
        k=Math.sin(t*2)
        mark(:glow,u,v,h*4,h*3.6,color,56,100+34*k,0,true)
        if key=='beam'
          mark(:streak,u,v,h*24,42,0xffd588,58,78,Math.sin(t*0.36)*26,true)
        elsif key=='reactor' || key=='wheel'
          mark(:ring,u,v,h*2.3,h*2.3,color,58,66,0,true)
          mark(:spark,u+h*Math.cos(t),v+h*Math.sin(t),23,23,WHITE,59,219,0,true)
        end
      else
        a=@g.field_cast[[:pedestrian,x,y,key]]
        return unless a
        n=key.to_i
        near=@g.hero.at(a.x,a.y)<2.4
        clip,frame,dir=a.atlas_pose(@g.time)
        citizen(a.x,a.y,n,dir,frame,clip,a.mark)
        u,v=sx(a.x),sy(a.y)
        if near && @scene.mode==:play && !@g.battle?
          line=if @g.morning? && !@g.abroad?
            ['再抬一块木板，咱们就歇一会儿。','今天起得早，坐到第一班车了。','早上好，调查员。'][n%3]
          elsif @g.zone==17
            ['家里还有没接到的人吗？','哪家的猫又在渡口等船。','别走远，等会儿还有一曲。'][n%3]
          elsif @g.zone==10
            ['退潮啦，快捡海螺去！','怪事，这儿的钟又慢了一分钟。','雨停了，可以看见对岸的灯塔了。'][n%3]
          else
            CHATTER[City.outer(@g.zone)%8][(n+x)%3]
          end
          label(u,v-91,line,17,WHITE,:center,45002,false,true)
        end
      end
    end
    def city_weather
      z=@scene.mode==:title ? 0 : @g.zone
      t=@clock
      z=0 if @scene.reel? && @g.script.key=='ash' && (1..3).cover?(@g.n)
      if [0,2,7].include?(z) && !@g.morning?
        49.times do |i|
          u=(i*431.73-t*(168+i)-@g.view_x*@cell)%W
          v=(i*733.54+t*(590+i*8)-@g.view_y*@cell)%H
          mark(:streak,u,v,20,7,0xd6ebff,53001,117,-105)
          p=(t*1.45+i*0.83)%1
          mark(:ring,(i*227-@g.view_x*@cell)%W,(i*189-@g.view_y*@cell)%H,54*p,22*p,WHITE,305,166*(1-p)) if i%6==0
        end
      else
        color=[16,30].include?(z) ? WHITE : ([3,9,15,29,31].include?(z) ? AQUA : GOLD)
        31.times do |i|
          u=(i*427.83+Math.sin(i+t*0.89)*30+t*27-@g.view_x*@cell)%W
          v=(i*337.21+t*([16,30].include?(z) ? 65 : -23)-@g.view_y*@cell)%H
          mark(:glow,u,v,13+i%5,16,color,53001,153+67*Math.sin(t*2+i),0,true)
        end
        if z==31
          put(file('Expedition/art/media/vignette'),W/2,H/2,W,H,53000,nil,0x080d22,207)
          [@g.hero,@g.pet].each { |a| mark(:glow,sx(a.x),sy(a.y),8*@cell,5*@cell,0x7ae3ff,829,108,0,true) }
        elsif @g.morning? || z==9 || z==29
          mark(:glow,92,50,1640,1160,0xffcd94,53001,46,0,true)
        end
      end
      if @scene.mode==:play && @g.entered
        f=@g.time-@g.entered
        box(0,0,W,H,NIGHT,53501,235*(1-f/0.36)) if f<0.36
      end
    end
  end
end

require_relative 'house_view'
