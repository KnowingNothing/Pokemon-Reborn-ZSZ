require_relative 'move_animation'
module Azure
  class Canvas
    MEDIA={fire:'fire',water:'ring',grass:'leaf',petal:'petal',ice:'shard',rock:'stone',psychic:'psychic',dark:'dark',gust:'wind',arc:'electric'}.freeze
    def medium(key,x,y,w,h,z,phase,alpha,angle=0)
      return if alpha<=0 || w<=0 || h<=0
      frame=(phase*32).floor%32
      put(file('Expedition/art/media/'+key),x,y,w,h,z,[frame%8*128,frame/8*128,128,128],nil,alpha,angle)
    end
    def field(p)
      x,y=sx(p[:x]),sy(p[:y])
      r=p[:rad]*@cell
      type=p[:type]
      color=TYPES[type][1]
      t=@now-p[:start]
      fade=[1,(p[:until]-@now)*1.4].min
      base={fire:0xa32510,grass:0x459818,ice:0x4fd9ef,water:0x218fd4,
            electric:0xe6951b,psychic:0xb25acc,dark:0x3e2b78}.fetch(type,0xdcb278)
      mark(:field,x,y,r*2,r*2,base,710,72*fade)
      mark(:ring,x,y,r*1.99,r*1.99,p[:team]==:wild ? RED : color,719,144*fade)
      mark(:glow,x,y,r*1.9,r*1.9,color,731,32*fade,0,true)
      6.times do |i|
        rot=i*2.4+p[:x]
        u=x+r*(i+4)*0.088*Math.cos(rot)
        v=y+r*(i+4)*0.088*Math.sin(rot)
        age=(t*(0.6+i*0.14)+i*0.141)%1
        a=(0.3+Math.sin(age*Math::PI)*0.7)*fade
        d=[36,r*0.42].min
        case type
        when :electric
          medium('electric',u,v,d*1.8,d,740,@clock*1.7+i*0.23,a*255,rot*137)
        when :water
          medium('ring',u,v,d*(1+age),d*0.62*(1+age),740,@clock*0.87+i*0.13,246*a)
        when :fire
          medium('smoke',u+4*age,v-d*(0.45+age),d*(1+age),d*1.30,739,@clock*0.55+i*0.17,a*72)
          medium('fire',u,v-d*0.44,d*1.17,d*(1.12+age*0.5),740,@clock*1.4+i*0.23,a*255)
        else
          if MEDIA[type]
            medium(MEDIA[type],u,v-14*age,d,d,740,@clock*0.72+i*0.19,a*235,age*39)
          else
            mark(type,u,v-14*age,d,d,color,740,a*235,age*39,true)
          end
        end
      end
      # A shrinking inner ring is the remaining lifetime, the outer rim stays
      # at the affected radius. Warm red rims designate hostile fields.
      age=1-t/(p[:until]-p[:start])
      mark(:ring,x,y,r*1.83*age,r*1.83*age,WHITE,739,98*fade)
    end

    # Rasterize one silhouette, with the rim inside the actual damage area.
    # The fill has one alpha even at the end of the windup. Its width never
    # depends on how many timing markers or sprites are drawn above it.
    def warning_disc(diameter)
      side=[(diameter*PIXELS/4).round*4,4].max
      cached=@warnings.delete(side)
      return @warnings[side]=cached if cached
      radius=side/2.0
      inner=[radius-2*PIXELS,0].max
      clear=[0,0,0,0].pack('C*')
      edge=[255,105,73,255].pack('C*')
      inside=[243,67,36,45].pack('C*')
      data=String.new(encoding:Encoding::BINARY)
      side.times do |i|
        y=i+0.5-radius
        outer=Math.sqrt(radius**2-y*y).round
        solid=y.abs<inner ? Math.sqrt(inner**2-y*y).round : 0
        wing=clear*(side/2-outer)+edge*(outer-solid)
        data<<wing<<inside*(solid*2)<<edge*(outer-solid)<<clear*(side/2-outer)
      end
      bitmap=Bitmap.new(side,side)
      bitmap.raw_data=data
      @warnings[side]=bitmap
    end

    def warning_edge(x,y,u,v,color)
      put(@white,(x+u)/2,(y+v)/2,Math.hypot(u-x,v-y),2,895,nil,color,248,degrees(u-x,v-y))
    end

    def warning(a)
      t=((@now-a[:start])/(a[:end]-a[:start])).clamp(0.0,1.0)
      u,v=sx(a[:x]),sy(a[:y])
      w=a[:rad]*2*@cell
      edge=t>0.8 ? 0xffe29a : 0xff6949
      move_animation(a,((t-0.54)/0.46).clamp(0.0,1.0)) if a[:caster] && t>0.54
      unless a[:style]==:cone || a[:style]==:line || (!a[:style] && a[:slot]==1)
        sp=put(warning_disc(w),u,v,w,w,891)
        sp.tone.set(0,105,69,0) if t>0.8
        return
      end
      x,y=sx(a[:ox]),sy(a[:oy])
      length=a[:len]*@cell
      return if length<1
      angle=degrees(a[:ux],a[:uy])
      start=a[:style]==:cone ? 0.18*@cell : w/2
      finish=a[:style]==:cone ? start+w/2 : w/2
      if a[:style]==:cone
        # A continuous trapezoid, matching the perpendicular test in contains?.
        put(file('Expedition/art/media/cone'),(u+x)/2,(v+y)/2,length,finish*2,891,nil,0xf34324,45,angle)
      else
        put(@white,(u+x)/2,(v+y)/2,length,w,891,nil,0xf34324,45,angle)
      end
      dx,dy=-a[:uy],a[:ux]
      [-1,1].each do |sign|
        warning_edge(x+sign*dx*start,y+sign*dy*start,u+sign*dx*finish,v+sign*dy*finish,edge)
      end
      warning_edge(u-dx*finish,v-dy*finish,u+dx*finish,v+dy*finish,edge)
      warning_edge(x-dx*start,y-dy*start,x+dx*start,y+dy*start,edge)
    end

    def effect(e)
      t=(@now-e[:start])/e[:life]
      u,v=sx(e[:x]),sy(e[:y])
      a=255*(1-t)
      case e[:kind]
      when :rustle
        7.times do |i|
          side=i.odd? ? -1 : 1
          x=u+side*(0.06+(0.26+i*0.08)*t)*@cell
          y=v-(0.18+Math.sin(t*Math::PI)*(0.36+i%3*0.16))*@cell
          medium('leaf',x,y,@cell*0.32,@cell*0.32,44002,@clock+i*0.15,a,side*t*170)
        end
      when :switch
        d=@cell*(0.44+2.78*t)
        mark(:ring,u,v,d,d*0.59,e[:color],44003,a,0,true)
        5.times do |i|
          mark(:spark,u+Math.cos(i*4.2)*d*0.5,v-@cell*(t*1.56+i%3*0.24),
               24,40,e[:color],44004,a)
        end
      when :steam
        5.times do |i|
          medium('steam',u+Math.sin(i*6.7+t*3)*@cell*0.32,v-@cell*(0.2+t+i*0.08),
                 @cell*(0.38+t),@cell*(0.7+t),44005,@clock*0.8+i*0.27,a*0.67)
        end
      when :reunion
        cy=v-0.65*@cell+Math.sin(t*13)*10
        fade=[1,t*6,(1-t)*6].min*255
        mark(:glow,u,cy,202,198,0xffcee8,43107,fade*0.66,0,true)
        walker('pkmn_mew',0,0,u,cy,map_metre,43110,fade)
        [0xff8c59,0x9bf7ff,GOLD].each_with_index do |c,i|
          phase=t*9+i*2.0944
          x,y=u+106*Math.cos(phase),cy-46+81*Math.sin(phase)
          mark(:glow,x,y,66,66,c,43111,fade,0,true)
          mark(:feather,x,y,36,43,c,43112,fade,10+23*Math.cos(phase))
        end
      when :dash
        dx,dy=e.values_at(:dx,:dy)
        mark(:streak,u+dx*30,v+dy*30-23,2*@cell,@cell*2,WHITE,44006,a*0.62,degrees(dx,dy),true)
      when :text
        label(u+48,v-48-72*t,e[:text],e.fetch(:size,27),e[:color],:center,45000,true,true,a*3)
      when :charge
        g=e[:area]; body=e[:source];x=sx(body.x);y=sy(body.y)-actor_height(body)*0.57
        z=depth(body.y)+88
        move_animation(g,((t-0.18)/0.82).clamp(0.0,1.0)) if t>0.18
        4.times do |i|
          angle=i*Math::PI/2+1.6*t
          rad=@cell*(0.18+(1-t)*0.69)
          mark(:spark,x+Math.cos(angle)*rad,y+Math.sin(angle)*rad,12+9*t,17+10*t,e[:color],z,210,angle*57,true)
        end
      when :metamorphosis
        12.times do |i|
          angle=i*Math::PI/6+t*5; rad=@cell*(0.3+Math.sin(t*Math::PI)*0.8)
          mark(i.odd? ? :gem : :spark,u+Math.cos(angle)*rad,v-@cell*(0.45+t)+Math.sin(angle)*rad*0.48,
               13+10*Math.sin(t*Math::PI),22,e[:color],44020,a,-angle*57,true)
        end
        label(u,v-@cell*1.95,e[:name],22,WHITE,:center,44024,true,true,a)
      when :bond
        3.times do |i|
          age=(t-i*0.12).clamp(0.0,1.0)
          next if age<=0
          xx=u+(i-1)*@cell*0.37+Math.sin(age*5+i)*6
          yy=v-@cell*(0.70+age*1.29)
          mark(:heart,xx,yy,21+age*10,21+age*10,i==1 ? e[:color] : 0xffabac,44020,255*(1-age))
        end
      when :remedy
        from=e[:source]
        hx=sx(from.x)+from.forward[0]*@cell*0.30;hy=sy(from.y)-actor_height(from)*0.53
        icon('item217',hx,hy,map_metre*0.22,44008) if t<0.72
        e[:who].each do |actor|
          f=t.clamp(0.0,1.0)
          x=hx+(sx(actor.x)-hx)*f;y=hy+(sy(actor.y)-actor_height(actor)*0.50-hy)*f
          mark(:spark,x,y-Math.sin(f*Math::PI)*23,20,31,0xa8ffbd,44009,a,0,true)
        end
      when :decoy
        mark(:shade,u,v-26,80,60,0x705c99,44003,100)
        icon(e[:id],u,v-34,69,44004)
      when :capture
        age=@now-e[:start];xx,yy=sx(e[:to][0]),sy(e[:to][1])
        f=(age/0.44).clamp(0.0,1.0);size=(1-((age-0.38)/0.28).clamp(0.0,1.0))
        h=field_height(e[:id],at:e[:to])
        if size>0.02
          sp=field_art(e[:id],false,e[:dir],2,xx,yy,h*size,depth(e[:to][1])+9,255,:hurt)
          sp.color.set(252,76,66,(1-size)*235) if sp
        end
        drop=((age-0.42)/0.30).clamp(0.0,1.0)
        yy0=yy-h*0.38
        px=u+(xx-u)*f;py=v-56+(yy0-v+56)*f-61*Math.sin(f*Math::PI)+(yy-yy0-9)*drop
        shake=0.0
        [0.9,1.38,1.86].each { |s| shake+=Math.sin((age-s)*22)*4*(1-(age-s)/0.30) if (age-s).between?(0,0.30) }
        pixel_ball(px+shake,py,19,44023,{'ball'=>0xb8433f,'great'=>0x3974b9,'ultra'=>0xb99c45,'dusk'=>0x408365}.fetch(e[:ball]),shake*0.4)
        mark(:arc,xx,yy-26,56,29,0xff4947,44024,210*(1-size),0,true) if age.between?(0.38,0.66)
        if age>=2.26
          7.times do |i|
            radius=(age-2.26)*130;a=i*0.9
            mark(:spark,xx+Math.cos(a)*radius,yy-14+Math.sin(a)*radius,10,15,e[:success] ? GOLD : WHITE,44025,220)
          end
        end
      when :ball
        x,y=sx(e[:to][0]),sy(e[:to][1])
        f=((t-0.23)/0.47).clamp(0.0,1.0)
        h=field_height(e[:id],at:e[:to])
        if t<0.80
          size=[1-(t-0.60).clamp(0.0,0.20)*4.6,1].min
          facing_mesh(e[:heading]) do
            field_art(e[:id],false,e[:dir],2,x,y,h*size,depth(e[:to][1])+9,255,:hurt)
          end
        end
        u+=((x-u)<=>0)*@cell*0.26;v-=actor_height(@g.hero)*0.55
        icon('item267',u+(x-u)*f,v+(y-h*0.43-v)*f-@cell*1.13*Math.sin(f*Math::PI),map_metre*0.18,44015)
        mark(:ring,x,y-18,116*(0.55+t),80*(0.55+t),GOLD,44016,230*(1-t),0,true) if f>=0.91
      when :attack
        attack_fx(e,t)
      end
    end

    def attack_fx(e,t)
      g=e[:area]; type=g[:type]; color=e[:color]
      move_animation(g,t,true)
      move=g[:move] || MOVES.fetch(type)[g[:slot]][0]
      name=MOVE_NAMES.fetch(move)
      label(sx(g[:ox]),sy(g[:oy])-@cell*(1.28+0.3*t),name,19,WHITE,:center,44012,true,true,255*(1-t))
    end
  end
end
