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
      @cell=(@g.city? ? 41 : 58)*@g.zoom
      @anchor=@g.city? ? (@scene.mode==:dialogue ? (@scene.script_id==:quay ? 0.34 : 0.52) : 0.59) : 0.52
      @now=@g.time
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
      @monsters=@g.near.select { |w| visible?(sx(w.x),sy(w.y),@cell*1.8) }
      @actors=[@g.hero,@g.pet]+@monsters.reject(&:down)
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
      name=trainer ? AVATARS[@g.avatar]+"_walk" : "pkmn_"+a.id
      name='trchar111' if trainer && @g.city? && @g.second_voice?
      scale=(trainer ? 2.0 : 1.81)*@g.zoom
      scale*=0.9 if @g.city?
      pulse_form=(a.id=='tangrowth' && a.trial==:park)
      dz=depth(a.y)+6
      guest=@scene.reel? && (trainer || !has_walker?(name))
      body=guest ? guest_size(a) : file("Graphics/Characters/"+name).height/4*scale
      body=@cell*2.78 if pulse_form
      span=body*0.71
      mark(:disc,u,v,span,span*0.36,INK,950,96)
      selected=(a==@g.focus && !down)
      if selected || (friendly && (@g.battle? || @now<@g.manual))
        color=friendly ? (trainer ? WHITE : AQUA) : RED
        mark(selected ? :target : :ring,u,v,span*1.52,span*0.78,color,959,250)
      end
      if @now<a.immune || @now<a.stun
        mark(:field,u,v-body*0.38,body*1.24,body*1.24,AQUA,dz+2,176)
      end
      frame=a.walk==0 ? 0 : (1+(a.walk*2.78).floor)%4
      frame=2 if down
      leap=Math.sin([1,(@now-a.lunge)/0.33].min*Math::PI)*@cell*0.34
      du,dv=a.forward
      lift=(!trainer && !down && a.walk==0 ? Math.sin(@now*4+a.x)*2 : 0)
      if guest
        sprite=guest_body(a,u+leap*du,v+lift+leap*(dv-0.4),body,frame,dz)
      elsif pulse_form
        sprite=pulse_sprite(u+leap*du,v+leap*(dv-0.4),dz)
      else
        sprite=walker(name,a.dir,frame,u+leap*du,v+lift+leap*(dv-0.4),scale,dz,down ? 140 : 255)
      end
      sprite.color.set(255,230,210,200) if @now-a.hit<0.15
      sprite.color.set(255,157,98,70+Math.sin(@now*15)*45) if a.cast
      at=v-body-9
      if !friendly
        button([:lock,a],u-span*0.73,v-body-16,span*1.46,body+36) if @scene.mode==:play && !down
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
