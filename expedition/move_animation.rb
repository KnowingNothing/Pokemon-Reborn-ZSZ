module Azure
  # Geometry is in projected field pixels. Windup and hit share the locked
  # cast segment. A moving target can visibly step out before contact.
  class Canvas
    def move_animation(g,progress,impact=false)
      slot=g[:slot]; move=g[:move] || MOVES.fetch(g[:type])[slot][0]
      col=TYPES.fetch(g[:type])[1]
      body=field_height(g[:caster],at:[g[:ox],g[:oy]])
      x=sx(g[:ox]); y=sy(g[:oy])-body*0.53-shadow_lift(g[:caster],body)
      u=sx(g[:x]); v=sy(g[:y])-[@cell*0.36,body*0.46].min
      dx=u-x;dy=v-y;d=[Math.hypot(dx,dy),1].max; nx=-dy/d;ny=dx/d
      z=depth([g[:oy],g[:y]].max)+80
      t=progress.clamp(0.0,1.0)
      r=g[:rad]*@cell
      alpha=impact ? 255*(1-t)**0.65 : 235
      # Small local drawing operations share perspective, opacity and depth.
      glyph=lambda do |key,px,py,w,h,c,rot=0|
        media=key==:streak && move==:WATERGUN ? 'waterjet' : MEDIA[key]
        if media
          # Seed from the locked cast, so camera motion never resets the loop.
          medium(media,px,py,w,h,z+3,@clock*(media=='electric' ? 2.4 : 1.23)+g[:ox]*0.17+w*0.003,alpha,rot)
        else
          mark(key,px,py,w,h,c,z+3,alpha,rot,true)
        end
      end
      line=lambda do |key,ax,ay,bx,by,width,color|
        glyph.call(key,(ax+bx)/2,(ay+by)/2,[Math.hypot(bx-ax,by-ay),1].max,width,color,degrees(bx-ax,by-ay))
      end
      ring=lambda do |px,py,rad,color,tilt=0.48|
        if g[:type]==:water
          medium('ring',px,py,rad*2.4,rad*2.4*tilt,z+4,@clock*1.2+rad*0.003,alpha)
        else
          glyph.call(:ring,px,py,rad*2,rad*2*tilt,color)
        end
      end
      fly=lambda do |key,i,n,bend,hop,w,h,rot,c|
        phase=impact ? 1 : ((t*(1+0.16*(n-1))-i*0.16)).clamp(0.0,1.0)
        lateral=Math.sin(phase*Math::PI)*bend
        angle=rot+phase*190
        if key==:fire
          tangent=Math::PI*Math.cos(phase*Math::PI)
          angle=degrees(dx+nx*bend*tangent,dy+(ny*bend-hop)*tangent)+90
        end
        glyph.call(key,x+dx*phase+nx*lateral,y+dy*phase+ny*lateral-Math.sin(phase*Math::PI)*hop,
                   w,h,c,angle) if phase>0 || i==0
      end
      p=impact ? 1.0 : t; px=x+p*dx;py=y+p*dy
      burst=lambda do |key,n,size,lift,spin|
        n.times do |i|
          a=i*2.39996;rad=r*(0.11+0.83*t)*(0.64+i%3*0.16)
          glyph.call(key,u+Math.cos(a)*rad,v+Math.sin(a)*rad*0.56-lift*@cell*Math.sin(Math::PI*t),
                     size*(1-t*0.42),size*(1-t*0.29),i.even? ? col : WHITE,a*57+spin*t)
        end
      end
      case move
      when :THUNDERSHOCK
        if impact then burst.call(:spark,5,24,0.23,50)
        else
          midx=x+dx*p*0.55+nx*@cell*0.16*Math.sin(t*18)
          midy=y+dy*p*0.55+ny*@cell*0.16*Math.sin(t*18)
          line.call(:arc,x,y,midx,midy,23,GOLD);line.call(:arc,midx,midy,px,py,17,WHITE)
        end
      when :THUNDERBOLT
        if impact
          line.call(:arc,u-14,v-@cell*(3.2-t),u,v,46*(1-t)+4,WHITE);ring.call(u,v,r*t,col)
        else
          line.call(:arc,x,y,px,py,35+16*Math.sin(t*19),col)
          line.call(:arc,x,y-4,px,py-4,12,WHITE)
        end
      when :DISCHARGE
        cx=impact ? u : px;cy=impact ? v : py
        8.times do |i|
          a=i*Math::PI/4+0.08*Math.sin(t*16+i);rad=r*(impact ? 0.38+0.62*t : 0.14+0.27*t)
          line.call(:arc,cx,cy,cx+Math.cos(a)*rad,cy+Math.sin(a)*rad*0.59,19,col)
        end
      when :MAGICALLEAF
        impact ? burst.call(:petal,5,22,0.27,135) : 3.times { |i| fly.call(:grass,i,3,(i-1)*@cell*0.82,18,19,25,i*110,[0x9aea76,0xecbbed,0x8bf6d1][i]) }
      when :RAZORLEAF
        if impact then burst.call(:grass,6,20,0.12,265)
        else
          3.times { |i| fly.call(:grass,i,3,(i-1)*@cell*0.23,4,34,12,-65,col) }
        end
      when :PETALBLIZZARD
        10.times do |i|
          a=i*0.94+t*5.0; rad=r*(impact ? 0.22+0.76*t : 0.16+0.28*t)*(0.57+0.12*(i%4))
          glyph.call(:petal,px+Math.cos(a)*rad,py+Math.sin(a)*rad*0.55-i%3*8,17,29,i.even? ? 0xffafcc : col,a*63)
        end
      when :EMBER
        impact ? burst.call(:fire,5,18,0.43,30) : 3.times { |i| fly.call(:fire,i,3,(i-1)*13,24+i*5,17,22,i*15,0xffaf49) }
      when :FLAMETHROWER
        8.times do |i|
          f=p*(i+1)/8.0;phase=t*19-i*0.85; width=@cell*(0.17+f*0.48)*(impact ? 1-t : 1)
          glyph.call(:fire,x+dx*f+nx*5*Math.sin(phase),y+dy*f-7*Math.sin(phase),width,width*1.3,i.even? ? col : 0xffc95d,degrees(dx,dy)-90)
        end
      when :HEATWAVE
        4.times do |i|
          f=(p-i*0.11).clamp(0.0,1.0); next if f==0
          rad=r*(impact ? 0.54+0.45*t : 0.15+0.45*f)
          glyph.call(:gust,x+dx*f,y+dy*f,rad*1.95,rad*0.82,i.odd? ? 0xffb355 : col,16*Math.sin(i+t*3))
        end
      when :AQUARING
        2.times { |i| ring.call(x,y+@cell*(0.13+i*0.18),@cell*(0.18+p*0.5+i*0.1),i.even? ? col : WHITE,0.32) }
      when :WATERPULSE
        3.times do |i|
          f=(p-i*0.12).clamp(0.0,1.0)
          ring.call(x+dx*f,y+dy*f,impact ? r*(0.14+0.85*t)-i*4 : 7+f*12-i*2,i.odd? ? WHITE : col,0.72)
        end
      when :WATERGUN
        if impact then burst.call(:water,6,15,0.46,160)
        else
          line.call(:streak,x,y,px,py,17,col);line.call(:streak,x,y-2,px,py-2,6,WHITE)
          glyph.call(:water,px,py,15,20,col,-degrees(dx,dy))
        end
      when :SURF
        6.times do |i|
          side=(i-2.5)/2.5;off=side*r*(0.4+0.52*p)
          rad=@cell*(0.25+0.34*(1-side.abs))*(impact ? 1-0.6*t : 0.45+0.55*p)
          wx=px+nx*off;wy=py+ny*off
          glyph.call(:gust,wx,wy-rad*0.55,rad*2,rad*1.4,0x45baff,30+side*25)
          glyph.call(:ring,wx,wy-rad*0.9,rad*1.35,rad*0.58,WHITE,side*16)
        end
      when :WATERSHURIKEN
        n=g[:caster]=='greninja_ash' ? 5 : 3
        if impact then burst.call(:water,n+2,21,0.32,220)
        else
          n.times do |i|
            f=(t*1.24-i*0.055).clamp(0.0,1.0);off=(i-(n-1)*0.5)*12*Math.sin(f*Math::PI)
            xx=x+dx*f+nx*off; yy=y+dy*f+ny*off
            4.times do |k|
              a=f*13+k*Math::PI/2;glyph.call(:gem,xx+7*Math.cos(a),yy+7*Math.sin(a),8,19,col,90-a*57)
            end
          end
        end
      when :TACKLE,:QUICKATTACK
        if impact then burst.call(move==:TACKLE ? :rock : :spark,move==:TACKLE ? 4 : 7,18,0.16,80)
        elsif move==:TACKLE then glyph.call(:gust,x,y+7,@cell*0.66,@cell*0.33,col,-degrees(dx,dy));glyph.call(:ring,px,py,22,22,col)
        else
          3.times { |i| f=[p-i*0.11,0].max;line.call(:streak,x+dx*f*0.51,y+dy*f*0.51,x+dx*f,y+dy*f,11-i*2,WHITE) }
        end
      when :SWIFT
        impact ? burst.call(:normal,8,19,0.26,240) : 5.times { |i| fly.call(:normal,i,5,(i-2)*17,19,20,20,i*43,GOLD) }
      when :BITE
        close=impact ? 1-t*0.52 : p
        2.times do |side|
          sign=side==0 ? -1 : 1
          4.times { |i| glyph.call(:gem,px+(i-1.5)*11,py+sign*(9+(1-close)*21+i%2*3),9,17,0xf2ddff,side*180) }
        end
      when :NIGHTSLASH
        3.times do |i|
          f=(t*1.5-i*0.15).clamp(0.0,1.0)
          cx=impact ? u : px;cy=impact ? v : py
          line.call(:streak,cx-25+i*9,cy+27,cx-25+i*9+f*41,cy+27-f*49,impact ? 8 : 12,i==1 ? WHITE : col)
        end
      when :DARKPULSE
        4.times { |i| f=(p-i*0.13).clamp(0.0,1.0); rad=impact ? r*(0.19+t*0.93)-i*8 : 9+f*13;ring.call(x+dx*f,y+dy*f,rad,i.odd? ? 0x9d71ca : 0x69438c,0.79) }
      when :CONFUSION
        3.times { |i| glyph.call(:psychic,px,py-i*4,18+13*i+13*t,13+8*i,col,12*Math.sin(t*9+i)) }
      when :PSYBEAM
        3.times do |i|
          ax=x;ay=y
          5.times do |j|
            f=p*(j+1)/5.0; offset=Math.sin(f*10-t*9+i*2.1)*10*f
            bx=x+dx*f+nx*offset;by=y+dy*f+ny*offset
            line.call(:streak,ax,ay,bx,by,6,[0xfa85cd,0x8adfff,0xffe287][i]); ax=bx;ay=by
          end
        end
      when :PSYCHIC
        3.times { |i| ring.call(px,py-(impact ? 1-t : t)*(i+1)*13,r*(0.23+0.18*i)*(impact ? 1-0.48*t : p),col) }
        glyph.call(:psychic,px,py-26,33,30,WHITE,t*90)
      when :ICESHARD
        impact ? burst.call(:gem,6,17,0.25,180) : fly.call(:gem,0,1,0,4,15,37,40,col)
      when :ICEBEAM
        line.call(:streak,x,y,px,py,22,col)
        6.times { |i| f=p*(i+1)/6.0; sign=i.even? ? 1 : -1;line.call(:streak,x+dx*f,y+dy*f,x+dx*f+nx*14*sign,y+dy*f+ny*14*sign,5,WHITE) }
      when :BLIZZARD
        12.times do |i|
          f=(t*1.35+i*0.093)%1; side=Math.sin(i*6.7+f*2)
          glyph.call(:ice,px+side*r,py+(f-0.62)*r*1.35,15+i%3*5,18,col,f*160+i*12)
        end
      when :ROCKTHROW
        impact ? burst.call(:rock,5,20,0.24,140) : fly.call(:rock,0,1,0,@cell*1.65,34,31,42,col)
      when :ROCKBLAST
        impact ? burst.call(:rock,9,17,0.20,170) : 4.times { |i| fly.call(:rock,i,4,(i-1.5)*9,12,17+i%2*6,18,i*39,col) }
      when :ROCKSLIDE
        8.times do |i|
          a=i*2.4;rad=r*(0.26+0.16*(i%4));fall=(t*1.6-i*0.08).clamp(0.0,1.0)
          xx=u+rad*Math.cos(a);yy=v+rad*0.57*Math.sin(a)
          glyph.call(:rock,xx,yy-(impact ? 0 : 1-fall)*@cell*2.4,24+i%3*6,27,col,i*49+fall*76)
          ring.call(xx,yy,7+t*17,col) if impact
        end
      when :VINEWHIP
        2.times do |i|
          bend=(i==0 ? -1 : 1)*Math.sin(t*Math::PI)*26
          line.call(:streak,x,y,px+nx*bend,py+ny*bend,7,0x82aa56)
          line.call(:streak,px+nx*bend,py+ny*bend,u,v,4,0x447f47)
        end
      when :LEECHSEED
        impact ? burst.call(:grass,5,13,0.13,60) : fly.call(:gem,0,1,8,50,11,14,0,0xc19c63)
      when :MUDSHOT,:POISONSTING
        5.times { |i| fly.call(:gem,i,5,(i-2)*19,move==:MUDSHOT ? 21 : 2,move==:MUDSHOT ? 13 : 6,16,i*40,move==:MUDSHOT ? 0x95694c : 0xb088d6) }
      when :SMOKESCREEN
        6.times { |i| medium('steam',px+Math.sin(i*3+t)*r*0.6,py-i*5,r*0.8,r*0.66,z+4,t+i*0.17,165) }
      when :SUBSTITUTE
        5.times { |i| glyph.call(:dark,x+(i-2)*10,y-4-i%2*8,12,22,col,t*77) }
      when :NIGHTDAZE
        12.times { |i| a=i*Math::PI/6;glyph.call(:gem,px+Math.cos(a)*r*t,py+Math.sin(a)*r*t*0.65,11,27,col,-a*58) }
      when :FLAMEWHEEL
        9.times { |i| a=i*0.7+t*8;glyph.call(:fire,px+Math.cos(a)*23,py+Math.sin(a)*23,16,23,col,-a*57) }
      when :BABYDOLLEYES,:CHARM
        glyph.call(:heart,px,py-12*Math.sin(Math::PI*t),22,25,0xffa2ce)
        2.times { |i| glyph.call(:shine,px+(i==0 ? -16 : 16),py-16,13,17,WHITE,24+t*72) }
      when :FAIRYWIND
        5.times { |i| fly.call(:petal,i,5,(i-2)*14,21,14,19,i*53,col) }
      when :DAZZLINGGLEAM
        6.times { |i| a=i*Math::PI/3+t*0.4;rad=(impact ? t : p)*r;line.call(:streak,px,py,px+rad*Math.cos(a),py+rad*Math.sin(a),9,i.odd? ? WHITE : col) }
      when :MISTYTERRAIN
        7.times { |i| a=i*0.8976+t*0.4; glyph.call(:glow,px+r*0.62*Math.cos(a),py+r*0.30*Math.sin(a),r*(0.4+t*0.3),r*0.36,0xf3bfe8) }
      end
    end
  end
end
