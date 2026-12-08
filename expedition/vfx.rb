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
      mark(:field,x,y,r*2,r*2,base,710,216*fade)
      mark(:ring,x,y,r*1.99,r*1.99,p[:team]==:wild ? RED : color,719,144*fade)
      mark(:glow,x,y,r*1.9,r*1.9,color,731,79*fade,0,true)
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

    def warning(a)
      t=(@now-a[:start])/(a[:end]-a[:start])
      u,v=sx(a[:x]),sy(a[:y])
      w=a[:rad]*2*@cell
      color=0xfc4535
      move_animation(a,((t-0.54)/0.46).clamp(0.0,1.0)) if a[:caster] && t>0.54
      if a[:slot]==1
        x,y=sx(a[:ox]),sy(a[:oy]); d=a[:len]*@cell
        angle=degrees(a[:ux],a[:uy])
        put(@white,(u+x)/2,(v+y)/2,d,w,891,nil,color,102,angle)
        put(@white,x+(u-x)*t/2,y+(v-y)*t/2,d*t,w,892,nil,0xff5e1f,95,angle)
        mark(:lane,(u+x)/2,(v+y)/2,d,w,color,895,218,angle)
        mark(:lane,x+(u-x)*t/2,y+(v-y)*t/2,d*t,w*0.94,0xffbd63,896,177,angle)
      else
        mark(:disc,u,v,w,w,color,891,119)
        mark(:disc,u,v,w*t,w*t,0xff6b23,892,78)
        mark(:alarm,u,v,w,w,color,895,219)
        mark(:alarm,u,v,w*t,w*t,0xffad71,896,129)
        mark(:target,u,v,w*0.51,w*0.51,WHITE,897,230)
      end
    end

    def effect(e)
      t=(@now-e[:start])/e[:life]
      u,v=sx(e[:x]),sy(e[:y])
      a=255*(1-t)
      case e[:kind]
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
        label(u+48,v-48-72*t,e[:text],27,e[:color],:center,45000,true,true,a*3)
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
