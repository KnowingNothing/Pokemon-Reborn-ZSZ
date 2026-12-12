module Azure
  class Game
    def target
      @locked=nil if locked && (locked.down || locked.distance(pet)>7.5)
      return locked if locked && world.sight?(pet.x,pet.y,locked)
      near.select { |w| !w.down && pet.distance(w)<=6.9 && world.sight?(pet.x,pet.y,w) }
          .min_by { |w| w.distance(pet) }
    end
    def lock(w)
      @locked=(@locked==w ? nil : w)
    end
    def hostile?(a,team)
      (team==:wild)!=(a.side==:wild)
    end
    def opponents(team)
      team==:wild ? [hero,pet] : near.reject(&:down)
    end
    def speed(a)
      return 0.0 if a.stun>time
      return 0.52 if a.ailment && a.ailment[0]==:mud && a.ailment[1]>time
      slow=world.wet?(a.x,a.y) ? 0.77 : 1.0
      ground.each do |g|
        next unless hostile?(a,g[:team]) && a.at(g[:x],g[:y])<g[:rad]
        next unless world.sight?(g[:x],g[:y],a)
        factor=case g[:type]
        when :fire,:dark then 1.0
        when :ice then 0.37
        when :rock,:grass,:electric then 0.54
        else 0.71
        end
        slow=[factor,slow].min
      end
      slow
    end

    # Use an explicit direction and impact point. Telegraph, VFX and damage
    # all consume the *same* immutable geometry; enemies cannot retarget a windup.
    def shape(a,b,slot)
      x,y=a.x,a.y
      u,v=a.forward
      reach=RANGE[slot]
      if b
        d=a.distance(b)
        reach=[reach,d].min unless slot==1
        if d>0.02
          u,v=(b.x-x)/d,(b.y-y)/d
          a.face(u,v)
        end
      else
        reach=[2.8,5.7,1.3][slot]
      end
      reach=world.reach(x,y,u,v,reach)
      radius=slot==1 ? 0.78 : slot==2 ? 2.16 : 1.03
      radius+=0.36 if a.trial
      move=move_for(a,slot)[0]
      reach=0 if move==:AQUARING
      type=move==:BABYDOLLEYES ? :fairy : move_element(a,slot)
      style=case move
      when :VINEWHIP,:FLAMETHROWER,:POISONSTING then :cone
      when :THUNDERBOLT,:QUICKATTACK,:WATERGUN then :line
      when :TACKLE then :line if a.trial
      end if campaign?
      if style
        reach=world.reach(x,y,u,v,style==:cone ? 4.3 : RANGE[1])
        radius=style==:cone ? 2.15 : 0.81
      end
      {x:x+u*reach,y:y+v*reach,ox:x,oy:y,ux:u,uy:v,len:reach,rad:radius,
        slot:slot,style:style,move:move,type:type,team:a.side,caster:a.field_species}
    end
    def contains?(g,a)
      line=g[:style]==:line || (!g[:style] && g[:slot]==1)
      unless line || g[:style]==:cone
        return a.at(g[:x],g[:y])<=g[:rad] && world.sight?(g[:x],g[:y],a)
      end
      dx=a.x-g[:ox]; dy=a.y-g[:oy]
      t=dx*g[:ux]+dy*g[:uy]
      t>=-0.01 && t<=g[:len]+0.01 && (dx*g[:uy]-dy*g[:ux]).abs<=(g[:style]==:cone ? 0.18+t*g[:rad]/[g[:len],0.01].max : g[:rad]) && world.sight?(g[:ox],g[:oy],a)
    end

    def skill(slot)
      accept_move(slot)
    end

    def resolve(source,g)
      type,slot=g[:type],g[:slot]
      color=TYPES[type][1]
      source.lunge=time
      source.pose!(Motion::MOVES.fetch(slot),time,Motion::RECOVERY.fetch(slot),0.5,1.0)
      sound(SOUNDS[type][slot])
      emit(:attack,g[:x],g[:y],0.52,area:g,color:color)
      move=g[:move] || MOVES[type][slot][0]
      if move==:AQUARING
        source.aqua_until=time+8.0
        deposit(:water,source.side,source.x,source.y,g[:rad],3.2)
        return
      end
      if campaign? && move==:SUBSTITUTE
        @decoy=Actor.new(source.id,source.x,source.y,1,:party)
        @decoy_until=time+4
        emit(:decoy,source.x,source.y,4.0,id:source.id)
        return
      end
      if campaign? && move==:QUICKATTACK
        move(source,g[:ux],g[:uy],[g[:len],1.5].min)
      end
      base=@power.fetch(move,55)
      amount=if source.side==:party
        [10,22,27][slot]+base*0.095+(level-1)*1.55+(source.max>=146 ? 5 : 0)
      else
        [10,13,16][slot]+(source.trial ? 9 : 0)
      end
      if campaign? && source.side==:party
        amount*=item_bonus(source)*1.25**partner_record(source.id).fetch('stages',0)
        family=KIN.fetch(source.id,source.id)
        amount*=1.35 if %w[bulbasaur cyndaquil mudkip].include?(family) && source.hp*3<=source.max && type==source.type
        amount*=1.18 if family=='eevee' && type==:normal
        amount*=1.5 if move==:NIGHTSLASH && rand<0.33
      end
      amount*=1.32 if source.form
      amount*=0.68 if source.weakened_until && source.weakened_until>time
      victims=opponents(g[:team])
      victims.each do |a|
        next if source.ailment && source.ailment[0]==:blind && source.ailment[1]>time && rand<0.48
        next unless contains?(g,a)
        apply_move_status(source,a,move,g) if campaign? && a.immune<=time
        next if [:CHARM,:SMOKESCREEN,:LEECHSEED].include?(move)
        if move==:BABYDOLLEYES
          a.weakened_until=time+6
          emit(:text,a.x,a.y-0.8,0.72,text:'攻击下降',color:0xffbadf)
          next
        end
        advantage=TYPES[type][4].include?(a.type)
        resisted=campaign? && RESISTS.fetch(type,[]).include?(a.type)
        scale=campaign? ? (advantage ? 1.5 : resisted ? 0.5 : 1) : (advantage ? 1.45 : a.type==type ? 0.8 : 1)
        alive=a.hp>0
        damage(a,(amount*scale).round,resisted ? :resist : advantage)
        if campaign? && a.side!=:wild && pet.id=='pikachu' && pet.distance(source)<1.8 && rand<0.2
          source.stun=time+0.65
        end
        change_form(true) if alive && a.hp==0 && a.side==:wild && source.equal?(pet)
      end
      # K draws three touching patches along the beam. A reaction applies
      # once per victim per cast, even if two patches spread into each other.
      return if move==:BABYDOLLEYES
      reacted={}
      if slot==1
        [0.18,0.50,0.82].each do |t|
          deposit(type,source.side,g[:ox]+g[:ux]*g[:len]*t,g[:oy]+g[:uy]*g[:len]*t,
                  g[:rad]*1.24,2.9,reacted)
        end
      else
        life=slot==2 ? 5.4 : type==:water ? 3.6 : 1.6
        deposit(type,source.side,g[:x],g[:y],g[:rad],life,reacted)
      end
    end

    def damage(a,n,advantage=false)
      return if a.down || a.immune>time
      a.hp=[0,a.hp-n].max
      a.hit=time
      if a.side==:trainer
        pet.express(:alarm,time) if pet.distance(a)<4.5 && world.sight?(pet.x,pet.y,a)
      else
        a.express(:alarm,time)
      end
      a.pose!(:hurt,time,0.28) unless a.animating?(time) && [:toss,:mend].include?(a.motion.clip)
      color=a.side==:wild ? (advantage==:resist ? 0xaeb4bc : advantage ? 0xffd04e : 0xffffff) : 0xff9b8e
      @impact_time=time if campaign?
      prefix=advantage==:resist ? '收效甚微… ' : advantage ? '效果绝佳! ' : ''
      emit(:text,a.x,a.y-0.87,0.73,text:"#{prefix}#{n}",color:color,size:advantage==:resist ? 18 : advantage ? 34 : 25)
      if a.side==:wild
        a.aggro=true
        finish(a) if a.hp==0
      end
    end

    def deposit(type,team,x,y,rad,life,reacted={})
      inside=ground.select { |h| Math.hypot(h[:x]-x,h[:y]-y)<[rad,h[:rad]].max }
      pool=inside.any? { |h| h[:type]==:water } || world.wet?(x,y)
      combo=if pool && type==:electric then '导电'
            elsif pool && type==:ice then '冻结'
            elsif type==:fire && inside.any? { |h| h[:type]==:grass } then '燎原'
            elsif type==:water && inside.any? { |h| h[:type]==:fire } then '灭火'
            end
      inside.each do |h|
        # Same-element repeated J should not erase a large, long-lived L.
        if h[:type]==type
          ground.delete(h) if h[:team]==team && h[:rad]<=rad && h[:until]<=time+life
        elsif combo
          ground.delete(h) if [:water,:fire,:grass].include?(h[:type])
        end
      end
      if combo
        emit(:steam,x,y,0.8) if combo=='灭火'
        rad*=1.48
        emit(:switch,x,y,0.55,color:TYPES[type][1])
        emit(:text,x,y-1.5,1.0,text:combo,color:TYPES[type][1]) if reacted.empty?
        opponents(team).each do |a|
          next if a.at(x,y)>rad || reacted[a] || a.immune>time || !world.sight?(x,y,a)
          reacted[a]=true
          if type==:electric || type==:ice
            a.cast=nil
            a.stun=time+(type==:ice ? 1.45 : 0.8)
          end
          damage(a,9) unless type==:water
        end
      end
      ground << {type:type,x:x,y:y,team:team,rad:rad,start:time,until:time+life}
    end
    def pulse
      ground.reject! { |g| time>=g[:until] }
      return if @pulse && time<@pulse
      @pulse=time+0.63
      # Multiple overlapping patches cannot stack healing or burn ticks.
      ([hero,pet]+near).each do |a|
        next if a.down || a.hp<=0
        if a.ailment
          key,expires,source=a.ailment
          if time>=expires
            a.ailment=nil
          elsif [:burn,:poison,:seed].include?(key)
            damage(a,4)
            source.hp=[source.max,source.hp+4].min if key==:seed && source && !source.down && source.hp>0
          end
        end
        next if a.down || a.hp<=0
        burn=false;heal=a.aqua_until && a.aqua_until>time
        ground.each do |g|
          next if a.at(g[:x],g[:y])>g[:rad]
          next unless world.sight?(g[:x],g[:y],a)
          if hostile?(a,g[:team])
            burn=true if [:fire,:dark].include?(g[:type])
          else
            heal=true if [:grass,:psychic,:fairy].include?(g[:type])
          end
        end
        a.hp=[a.max,a.hp+4].min if heal
        damage(a,4) if burn
      end
    end

    def reset_wild(w)
      w.x,w.y=w.home
      w.aggro=w.cast=w.down=w.path=nil
      w.hp=w.max
      w.clear_motion
      w.clear_expression
      w.weakened_until=nil
      w.stun=-1
      w.ready=time+1
      place_clear(w,w.x,w.y)
    end

    def enemy_ai(dt)
      near.each do |w|
        if w.down
          reset_wild(w) if !w.trial && time>w.down+55 && w.distance(hero)>6
          next
        end
        prey=w.distance(hero)<w.distance(pet) ? hero : pet
        prey=@decoy if @decoy && time<@decoy_until && w.distance(@decoy)<6
        d=w.distance(prey)
        next if w.stun>time
        if w.aggro
          if d>9.2 || w.at(*w.home)>(w.trial ? 15 : 10)
            reset_wild(w)
            if w.trial
              w.down=time
              say('已离开试炼，靠近石坛可重新挑战。')
            end
          elsif w.cast
            if w.cast[:end]<=time
              cast=w.cast; w.cast=nil
              resolve(w,cast)
              w.ready=time+(w.trial ? 0.73 : 1.20+(w.home[1]%5)*0.075)
            end
          elsif d<4.2 && time>=w.ready && world.sight?(w.x,w.y,prey)
            slot=(w.serial+(w.trial ? 1 : 0))%(w.trial ? 3 : 2)
            wait=slot==2 ? 1.21 : slot==1 ? 0.84 : 0.92
            w.serial+=1; w.walk=0
            w.express(:effort,time,wait)
            w.cast=shape(w,prey,slot).merge(start:time,end:time+wait)
          else
            stop=(d<2 && !world.sight?(w.x,w.y,prey)) ? 0.5 : 1.85
            steer_to(w,prey.x,prey.y,dt*(w.trial ? 3.65 : 2.6)*speed(w),stop)
          end
        elsif d<4.5 && world.sight?(w.x,w.y,prey)
          w.aggro=true
          w.express(:alarm,time)
          w.ready=time+0.33+((w.home[0]*3+w.home[1])%6)*0.10
          emit(:text,w.x,w.y-0.96,0.63,text:"!",color:0xffdf75)
        elsif d<16
          u,v=w.home
          t=time*0.69+u
          steer_to(w,u+0.92*Math.cos(t),v+0.54*Math.sin(t),dt*0.51,0.21)
        end
      end
    end
  end
end
