module Azure
  class Canvas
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
          mark(:arc,u,v,d*1.7,d,color,740,a*255,rot*137)
          mark(:arc,u,v,d*1.61,d*0.68,WHITE,741,a*231,rot*137)
        when :water
          mark(:ring,u,v,d*(1+age),d*0.6*(1+age),0xe3fdff,740,236*a)
        when :fire
          mark(type,u,v-10*age,d,d*(0.93+age),0xff5918,740,a*255)
          mark(type,u,v-8*age,d*0.7,d*(0.8+age),0xffdf64,741,a*227,0,true)
        else
          mark(type,u,v-14*age,d,d,color,740,a*235,(type==:ice ? age*59 : 0),true)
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
      when :reunion
        cy=v-0.65*@cell+Math.sin(t*13)*10
        fade=[1,t*6,(1-t)*6].min*255
        mark(:glow,u,cy,202,198,0xffcee8,43107,fade*0.66,0,true)
        walker('pkmn_mew',0,0,u,cy,2.15,43110,fade)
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
      when :ball
        x,y=sx(e[:to][0]),sy(e[:to][1]); f=[1,t*1.75].min
        icon("item267",u+(x-u)*f,v+(y-v)*f-27-115*Math.sin(f*Math::PI),51,44015)
        mark(:glow,x,y-28,285,285,GOLD,44005,a*2,0,true) if f>=1
      when :attack
        attack_fx(e,t)
      end
    end

    def attack_fx(e,t)
      g=e[:area]; type=g[:type]; color=e[:color]
      u,v=sx(g[:x]),sy(g[:y])-0.36*@cell
      x,y=sx(g[:ox]),sy(g[:oy])-0.36*@cell
      dx=u-x; dy=v-y
      len=[24,g[:len]*@cell].max
      angle=degrees(dx,dy)
      r=g[:rad]*@cell
      a=255*(1-t**1.4)
      z=1310
      if type==:electric
        2.times do |i|
          src=g[:slot]==2 && i==0
          mx=src ? u : x+dx*0.5
          my=src ? v-180 : y+dy*0.5
          rot=src ? -90 : angle+i*180
          beam=src ? 360 : len
          w=(74+23*Math.cos(t*42+i))*(1-t*0.68)
          mark(:glow,mx,my,beam*1.25,w*1.35,color,z,a*0.36,rot,true)
          mark(:arc,mx,my,beam,w,color,z+1,a,rot)
          mark(:arc,mx,my,beam,w*0.50,WHITE,z+3,a,rot,true)
        end
      else
        along=[1,t*3].min
        length=along*len
        mark(:glow,x+dx*along/2,y+dy*along/2,length*1.3,r*1.2,color,z,a*0.44,angle,true)
        mark(:streak,x+dx*along/2,y+dy*along/2,length,r*2.1,color,z+2,a,angle)
        if g[:slot]==1
          mark(:streak,x+dx*along/2,y+dy*along/2,length,r,WHITE,z+3,a,angle,true)
        end
        mark(type,x+dx*along,y+dy*along,58,64,color,z+5,a)
      end
      mark(:glow,u,v,r*1.98,r*1.98,color,z+6,a*0.46,0,true)
      mark(:spark,u,v,54,69,WHITE,z+9,a*0.77,t*130,true)
      spread=r*(0.36+t*1.3)
      mark(:gust,u,v,spread*2,spread*2,color,z+8,a,t*190,true)
      12.times do |i|
        phi=i*2.4
        rad=spread*(0.65+i%4*0.18)
        kind=i%3==0 ? type : :streak
        mark(kind,u+rad*Math.cos(phi),v+rad*Math.sin(phi),23,23,
             i.odd? ? color : WHITE,z+7,a,-phi*57.3,i.odd?)
      end
    end
  end
end
