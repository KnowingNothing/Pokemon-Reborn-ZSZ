module Azure
  module City
    class Run
      attr_reader :surge,:squad,:gym_moves
      def gym_lights; step==:volt || done?(:volt) ? 5 : [(@gym_moves||0)/3,5].min; end
      def contest(key)
        supply
        @battle_key=key
        @gym_moves=0 if key==:gym
        @task=(key==:short ? 2 : 0) unless EXTRA_BEATS.key?(key)
        clear_marker
        @surge=nil; @squad=[]
        x,y=location(key)
        if [:cain,:factory].include?(key) && hero.at(x,y)>4.8
          move_party(*world.nearest(x,y+1.5))
        end
        # Open courtyards. Opponents enter the player's current map; each
        # keeps its own windup, position, targeting and cooldown.
        WAVES.fetch(key).each_with_index do |(id,hp),i|
          u,v=world.nearest(x+(i==0 ? 3 : -3), y+1)
          a=Performer.new(id.to_s,u,v,hp,:wild)
          a.trial,a.aggro,a.ready=key,true,time+1.05+i*0.77
          @squad<<a
          emit(:switch,u,v,0.62,color:TYPES[a.type][1])
        end
        if SUPPORT[key]
          u,v=world.nearest(x,y+3)
          @ally=Performer.new(SUPPORT[key].to_s,u,v,155,:ally)
          @ally.ready=time+(key==:factory ? 8.0 : 1.6)
        end
        @wild.concat(@squad)
        @next_surge=time+2.7; @season=0
        @won_at=nil
        refresh
      end
      def finish(w)
        return super unless w.trial
        w.down=time; w.cast=w.aggro=nil; w.hp=0
        emit(:switch,w.x,w.y,0.82,color:TYPES[w.type][1])
        @won_at=time if @squad.all? { |a| a.hp<=0 }
      end
      def damage(a,n,advantage=false)
        # Partner and the player can both be hit. Moderate the spike when
        # two trainers and the arena discharge together.
        n=(n*0.76).ceil if a.side!=:wild && battle_key && @squad.length>1
        super(a,n,advantage)
      end
      def rescue_party
        return super unless battle_key==:cain
        settle(false)
      end
      def battle_tick(dt)
        return settle(false) if @squad.any? { |a| a.down && a.hp>0 }
        if @won_at
          settle(true) if time-@won_at>=0.55
          return
        end
        if ally && battle_key==:factory
          if time>=ally.ready
            @squad.reject(&:down).each do |a|
              a.stun=time+1.45; a.cast=nil
              emit(:switch,a.x,a.y,0.55,color:0xffdd63)
            end
            ally.pose!(:burst,time,0.5)
            sound('Thunder Wave')
            ally.ready+=8.0
          end
        elsif ally
          other=@squad.reject(&:down).min_by { |a| a.distance(ally) }
          if other
            steer_to(ally,other.x,other.y,dt*3.45,2.5)
            if ally.ready<=time && other.distance(ally)<4.6 && world.sight?(ally.x,ally.y,other)
              ally.lunge=time
              ally.face(other.x-ally.x,other.y-ally.y)
              ally.pose!(:strike,time,0.30,0.5,1.0)
              g=shape(ally,other,0)
              emit(:attack,g[:x],g[:y],0.54,area:g,color:TYPES[ally.type][1])
              damage(other,14)
              deposit(ally.type,:party,other.x,other.y,0.92,2.18)
              ally.ready=time+2.8
            end
          end
        end
        if surge && time>=surge[:end]
          [hero,pet].each { |a| damage(a,13) if contains?(surge,a) }
          deposit(surge[:type],:wild,surge[:x],surge[:y],surge[:rad],2.8)
          emit(:switch,surge[:x],surge[:y],0.48,color:TYPES[surge[:type]][1])
          @surge=nil
        elsif !surge && time>=@next_surge && [:gym,:school,:park,:years,:flight].include?(battle_key)
          weather={gym: :electric, flight: :psychic, years: %i[grass fire rock ice][@season%4]}
          @season+=1
          @surge={type:weather.fetch(battle_key,:grass),x:hero.x,y:hero.y,
                  start:time,end:time+1.15,slot:2,rad:[:park,:years,:flight].include?(battle_key) ? 2.42 : 1.6}
          @next_surge=time+(battle_key==:years ? 3.4 : 4.85)
        end
      end
      def settle(won)
        pet.form=pet.aqua_until=nil;@form_used=false
        clear_actions
        key=battle_key
        @battle_key=@ally=@locked=@focus=@surge=nil
        @wild.reject!(&:trial)
        @ground.clear
        @saving=true
        refresh
        if key==:cain
          supply
          @potions+=3 if won
          @record['cain']=won ? 0 : 1
          set_step(:cain_after,true)
          say(won ? '教学战胜出 · 伤药 ×3' : '凯恩收回了尼多力诺。',3)
          if won
            award(@squad.first)
            train(pet.id)['xp']-=24
          end
          return
        end
        unless won
          say('已脱离交战。回到原地按 F，就能重新挑战。')
          return
        end
        award(@squad.first)
        supply
        if key==:short || EXTRA_BEATS.key?(key)
          begin_event(key==:short ? :light_done : BEATS[key][4])
        else
          set_step(BEATS[key][4],true)
        end
      end
    end
  end
end
