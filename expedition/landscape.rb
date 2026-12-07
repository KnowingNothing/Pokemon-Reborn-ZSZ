require_relative 'field_framing'

module Azure
  class Canvas
    # Source rectangles in the unmodified transparent prop sheet, and height
    # in map cells. Atlas images, ground cover and HUD have separate scales.
    GROVE = [
      [13,15,290,281],[358,10,227,287],[640,15,283,278],[955,13,290,284],
      [13,354,280,215],[358,366,230,192],[660,332,249,246],[1023,332,167,263],
      [15,610,287,306],[330,627,284,280],[691,605,180,314],[952,636,296,267],
      [12,951,289,278],[356,949,216,274],[660,992,240,201],[953,942,287,288]
    ]
    HEIGHTS=[2.82,3.25,3.04,2.87,1.2,1.08,1.62,2.2,4.18,3.12,4.5,3.54,2.64,1.4,0.97,1.94]

    def landscape
      anchor=@g.city? ? (@scene.mode==:dialogue ? (@scene.script_id==:quay ? 0.34 : 0.52) : 0.59) : 0.52
      fit_field_camera(anchor)
      @now=@g.time
      set_field_light
      x,y=@g.view_x,@g.view_y
      @vx=x; @vy=y
      if @g.city?
        draw_district
      else
        l,r=((x+0.5-W*0.5/@cell)/16).floor,((x+0.5+W*0.5/@cell)/16).floor
        t,b=((y+0.5-H*@anchor/@cell)/16).floor,((y+0.5+H*(1-@anchor)/@cell)/16).floor
        box(0,0,W,H,0x2076a2,0)
        (t..b).each do |j|
          (l..r).each do |i|
            next if i<0 || j<0 || i*16>=@g.world.width || j*16>=@g.world.height
            # A one pixel overlap prevents cracks at fractional camera scales.
            put(chunk(i,j),sx(i*16+7.5),sy(j*16+7.5),@cell*16+1.6,@cell*16+1.6,1)
          end
        end
      end
      @monsters=@g.near.select do |a|
        extent=@collection['mon'].fetch(actor_art_id(a)).fetch('reach')*@pokemon_scale*map_metre
        visible?(sx(a.x),sy(a.y),[extent,@cell*1.2].max)
      end
      @actors=[@g.hero,@g.pet]+@monsters.reject(&:down)
      start_attention
      if @g.city?
        streets
      else
        @g.world.each_prop(x,y,W*0.5/@cell+3) { |p| scenery(*p) }
      end
      @g.ground.each { |p| field(p) }
      if @g.post
        u,v=sx(@g.post[0]),sy(@g.post[1])
        mark(:glow,u,v,@cell*1.6,@cell*1.1,INK,933,170)
        mark(:target,u,v,@cell*1.5,@cell*0.9,AQUA,936)
      end
      @monsters.each do |a|
        warning(a.cast) if a.cast
        creature(a)
      end
      creature(@g.hero)
      creature(@g.pet)
      @g.fx.each { |e| effect(e) }
      @g.city? ? city_weather : weather(@g.zone)
    ensure
      finish_attention
      @next_cast=@field_actor=nil
      @actor_feet=nil
      @on_ground=false
    end

    def visible?(u,v,size)
      u>=-size && u<=W+size && v>=-size && v<=H+size
    end
    def depth(y); 4500+y*100; end
    def scenery(x,y,i)
      u=sx(x); v=sy(y)
      return if v< -46 || !visible?(u,v,i==10 ? @cell*4.6 : @cell*3.6)
      seen=i==14 && @g.opened.include?(y*@g.world.width+x)
      rect=GROVE[i]
      h=HEIGHTS[i]*@cell
      h*=0.83+((x*13+y*17)%29)*0.011 if i<5
      w=h*rect[2]/rect[3]
      covered=@actors.any? do |a|
        a.y<y+0.02 && (a.x-x).abs*@cell<w*0.48+15 && (y-a.y)*@cell<h-8
      end
      alpha=covered ? 76 : (seen ? 153 : 255)
      mark(:glow,u+0.17*w,v+0.01*h,w*1.26,0.47*w,0x103336,290,155)
      mark(:disc,u,v,w*0.68,0.29*w,0x16392f,300,65) if i>=8
      b=file("Expedition/art/grove")
      put(b,u,v-h*0.5+0.32*@cell,w,h,depth(y),rect,seen ? 0x785838 : nil,alpha)
      if i==10 && @g.bag.key?('mew') && !covered
        vv=v-h*0.74
        mark(:glow,u,vv,2.5*w,2.2*w,GOLD,depth(y)+1,85,0,true)
        mark(:shine,u,vv,w,w,WHITE,depth(y)+4,152,@clock*24,true)
      end
      if !covered && [6,9,10,14,15].include?(i) && !seen
        light=i==6 || i==15 ? AQUA : GOLD
        vv=v-h*(i==10 ? 0.72 : 0.40)
        pulse=0.6+0.35*Math.sin(@now*3.3+x)
        mark(:glow,u,vv,w,w,light,depth(y)+2,100*pulse,0,true)
        mark(:spark,u+w*0.19,vv-13,20,22,WHITE,depth(y)+3,255*pulse)
      end
    end

    def creature(a)
      friendly=a.side!=:wild
      down=a.down
      return if down && (@g.time>down+12 || !@g.recruitable(a))
      u=sx(a.x); v=sy(a.y)
      trainer=a.side==:trainer
      id=actor_art_id(a)
      body=field_height(id,trainer)
      clip,frame,dir,phase=a.atlas_pose(@now,@scene.mode==:dialogue ? @clock : @now)
      dz=depth(a.y)+6
      # Size the selection mark from the footprint. Small targets keep a
      # generous clickable area independently of the painted silhouette.
      if trainer
        span=body*0.58; tall=body
      else
        entry=@collection['mon'].fetch(id)
        index=dir*Motion::COUNTS.fetch(clip)+frame
        pose=entry['frames'].fetch(clip.to_s).fetch(index)
        pixels_per_unit=body/entry.fetch('rise')
        width=pose[2]*pose[4]*pixels_per_unit
        tall=pose[3]*pose[4]*pixels_per_unit
        rest=entry['rect'][dir]
        left_offset=(pose[0]-rest[0]-rest[2]*0.5)*pixels_per_unit
        sole=@soles['mon'][id][clip.to_s][index]
        top_offset=(pose[1]-sole)*pixels_per_unit-shadow_lift(id,body)
        span=width.clamp(@cell*0.50,@cell*3.1)
      end
      selected=(a==@g.focus && !down)
      if selected || (friendly && (@g.battle? || @now<@g.manual))
        color=friendly ? (trainer ? WHITE : AQUA) : RED
        mark(selected ? :target : :ring,u,v,span*1.52,span*0.78,color,959,250)
      end
      if @now<a.immune || @now<a.stun
        mark(:field,u,v-body*0.38,body*1.24,body*1.24,AQUA,dz+2,176)
      end
      du,dv=a.forward
      if a.dash_vector
        dx,dy,at=a.dash_vector
        left=(1-(@now-at)/0.22).clamp(0.0,1.0)**2
        u-=dx*@cell*left; v-=dy*@cell*left
      end
      lift=0.0
      if clip==:dodge
        lift=body*0.15*Math.sin(phase*Math::PI)
      elsif clip==:run
        lift=body*0.034*Math.sin(phase*Math::PI*2)**2
      end
      if [:strike,:beam,:burst].include?(clip)
        # Windup, contact and recovery stay continuous between sampled cels.
        keys=Motion::REACH
        pos=phase.clamp(0.0,1.0)*6; idx=pos.floor; f=pos-idx
        reach=(keys[idx]+((keys[idx+1]||keys[idx])-keys[idx])*Motion.ease(f))*@cell
        dx,dy=[[0,1],[-1,0],[1,0],[0,-1]].fetch(dir)
        u+=dx*reach;v+=dy*reach
        lift+=reach.abs*0.25
      elsif clip==:greet && !trainer
        apex=Motion::REACH_POSE
        hop=phase<apex ? Motion.ease((phase-0.08)/(apex-0.08)) : Motion.ease((1-phase)/(1-apex))
        reach=hop*@cell*0.27
        u+=du*reach; v+=dv*reach
        # A knee-high partner springs up to the outstretched hand. Its body
        # and its shadow keep their normal size throughout the greeting.
        hand=actor_height(@g.hero)*0.40
        lift+=[hand-body*0.82,0.0].max*hop+reach*0.22
      elsif clip==:hurt
        recoil=Math.sin(phase*Math::PI)*@cell*0.23
        u-=du*recoil;lift+=recoil*0.38
      end
      @actor_feet=[u,v,lift]
      @field_actor=a; @rendered_head=nil
      v-=lift
      sprite=field_art(id,trainer,dir,frame,u,v,body,dz,down ? 140 : 255,clip)
      @actor_feet=@field_actor=nil
      sprite.color.set(255,230,210,200) if @now-a.hit<0.15
      sprite.color.set(255,157,98,70+Math.sin(@now*15)*45) if a.cast
      @rendered_head.color=sprite.color if @rendered_head && @now-a.hit<0.15
      at=v+(trainer ? -tall : top_offset)-9
      if !friendly
        if @scene.mode==:play && !down
          hit_w=[48,width+18].max; hit_h=[48,tall+22].max
          if [width,tall].max>@cell*3.5
            # The page is cropped to the union of several frames. Test the
            # current cel's alpha on click so empty sky stays walkable.
            rect=sprite.src_rect
            left=(sprite.x-sprite.ox*sprite.zoom_x)/PIXELS
            top=(sprite.y-sprite.oy*sprite.zoom_y)/PIXELS
            button([:lock,a],left,top,rect.width*sprite.zoom_x/PIXELS,rect.height*sprite.zoom_y/PIXELS,sprite)
          else
            button([:lock,a],u+left_offset+(width-hit_w)/2,v+top_offset+(tall-hit_h)/2,hit_w,hit_h)
          end
        end
        if @g.recruitable(a)
          icon("item267",u,at-12,31,43995)
          label(u+20,at-15,down ? "#{(down+12-@now).ceil}" : "E",17,GOLD,:left,44000,true,true)
        elsif selected || a.aggro
          label(u,at-17,a.name,18,a.trial ? GOLD : WHITE,:center,43991,true,true)
        end
        if !down && (a.aggro || selected)
          length=a.trial ? 104 : 67
          box(u-length/2-2,at-1,length+4,9,INK,43995)
          bar(u-length/2,at+1,length,5,a.hp.to_f/a.max,RED,43996)
        end
      elsif !trainer && @now<@g.manual
        mark(:arrow,u,at,23,25,AQUA,43999,255,-90)
      end
    end

    def weather(zone)
      # Layered flying pollen, snow and petals. Drift relative to camera.
      petal=[1,2].include?(zone)
      col=[GOLD,0xffb5d6,0xffa95c,0xffffff,AQUA,WHITE][zone]
      22.times do |k|
        u=(k*197.7+Math.sin(@clock*1.1+k)*38+@clock*13-@g.view_x*77)%W
        v=(k*359.1+@clock*(petal || zone==3 ? 29 : -11)-@g.view_y*77)%H
        a=(1+Math.sin(@clock*1.9+k*4))*86
        size=petal ? 14 : 5+k%5
        mark(petal ? :petal : :spark,u,v,size,size,col,57990,a,k*32+@clock*70)
      end
    end
  end
end
