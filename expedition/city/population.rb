module Azure
  module City
    class Run
      def cast_revision
        [world,zone,@house,step,event,event==:quay && page.to_i>=3,event==:quay && page.to_i>=5,
         @task,record.size,battle_key,pet.id]
      end

      def interaction_spaces
        return super if @house
        return [] unless DETAIL[zone]
        keys=targets.compact.map { |key| location(key) }.select { |x,y| City.area(x,y)==zone }
        keys+sites.map { |id| POINT.fetch(id) }+routes.values+(PADS[step]||[])
      end

      SITE_VISITORS={shadow:'absol',years:'celebi',sky:'latias',gloves:'lucario',conch:'lapras'}.freeze
      def site_visitor(id)
        return if battle_key
        return if (id==:sky && !activated?(:ice)) || (id==:conch && !done?(:ferryman))
        name=id==:masked && done?(:fox) ? 'zorua' : SITE_VISITORS[id]
        name if name!=pet.id
      end
      def field_marks
        return super if @house
        z=zone
        return unless DETAIL[z]
        targets.each do |key|
          next unless key
          x,y=location(key)
          next unless City.area(x,y)==z
          who=BEATS.fetch(key)[2]
          if CAST.fetch(who)[1] && key!=:relay
            u=x+(key==:breaker ? 1.58 : 0);v=y-(battle_key && key==step ? 2.15 : 1.12)
            yield [:contact,key],who.to_s,u,v,true,:stand
          end
          next unless key==step && !battle_key
          (COCAST[key]||[]).each_with_index do |person,i|
            dx,dy=[[1.7,-1.12],[-1.68,-1.06],[key==:park ? -3.51 : 3.43,-1.12]].fetch(i)
            yield [:support,key,i],person.to_s,x+dx,y+dy,true,:stand
          end
        end
        sites.each do |id|
          x,y=POINT.fetch(id);name=site_visitor(id);who=SITES.fetch(id)[1]
          if name || CAST.fetch(who)[1]
            yield [:site,id],name || who.to_s,x,y-1.12,!name,:stand
          end
        end
        if z==3
          x,y=POINT.fetch(:park)
          if step==:park && !battle_key
            yield :park,'tangrowth_pulse',x+3,y,false,:stand
          elsif step==:uplink || done?(:uplink)
            yield :park,'tangrowth',x+2,y+1,false,:stand
          end
        elsif z==4 && [:quay,:radio].include?(step)
          x,y=POINT.fetch(:quay)
          rescued=step==:radio || (event==:quay && page.to_i>=5)
          u=x-(rescued ? 2.35 : 3.35);v=y+(rescued ? 1.08 : 5.83)
          yield :quay_pup,'popplio',u,v,false,:water
          yield :quay_grimer,'grimer',u-1.4,v+0.35,false,:water if event==:quay && page.to_i>=3
        elsif z==17 && done?(:verdict)
          x,y=POINT.fetch(:bowl)
          yield :tide_family,'zhou',x+1.55,y,true,:stand
        elsif z==18
          x,y=POINT.fetch(:verdict)
          yield :altar,'arceus',x,y-1.45,false,:altar
          if second_voice?
            yield :moon_voice,'trainer',*POINT.fetch(:moon),true,:stand
          elsif !done?(:verdict)
            x,y=POINT.fetch(done?(:hinge) ? :verdict : :sun)
            yield :tide_family,'zhou',x-2.5,y+0.45,true,:stand
          end
        end
        DETAIL[z].each do |x,y,key|
          next unless key.match?(/\A\d+\z/)
          spot=world.nearest(x,y)
          next unless spot
          u,v=spot
          patrol=key.to_i.even? && world.walk?(u-1,v) && world.walk_segment?(u-1,v,u+1,v)
          yield [:pedestrian,x,y,key],key,u,v,true,patrol ? :patrol : :stand
        end
      end
    end

    class Reel
      def cast_revision
        [world,@n,@house,script.key,@kind,@battle_key,pet.id,event==:reel && page.to_i>=4]
      end
      def interaction_spaces
        return Game.instance_method(:interaction_spaces).bind(self).call if @house
        return [] unless n
        marks=[waypoint,pair].compact
        return marks unless waypoint && world.zone(*waypoint)==zone
        root=world.nav_anchor(hero.x,hero.y);goal=world.nav_anchor(*waypoint)
        if root && goal
          # Stage the ensemble around the final approach to the objective.
          # In a narrow cave a visitor must leave the entrance itself clear.
          marks+=world.trail(Grid::Position.new(*root),goal,400).last(14)
        end
        marks
      end
      # These visitors have a six-metre or wider full animation envelope.
      # Give the wings and crest their original stage marks beside a switch.
      WIDE_GUESTS=%i[arbok arceus articuno charizard dialga garbodor giratina gyarados hooh kyurem
                     latias_mega lugia mewtwo moltres ninetales onix palkia raichu_y rayquaza
                     reshiram xerneas yveltal zapdos zekrom].freeze
      def speaker_mark(who,x,y)
        return [x,y-1.45,0,:altar] if zone==18 && who==:arceus
        if zone==21 && who==:gyarados
          point=kind=='hold' ? [207,242] : [437,138]
          return [*City.position(21,*point),kind=='hold' ? 2 : 1,:pool]
        end
        if WIDE_GUESTS.include?(who)
          side=pair && pair[0]>x ? -1 : 1
          left=City.origin(zone)[0]
          side=-side unless (x+side*3.0).between?(left+4,left+City.size(zone)[0]-4)
          return [x+side*3.0,y-2.7,side>0 ? 1 : 2,nil]
        end
        [x,y-2.28,0,nil]
      end
      def field_marks
        return Game.instance_method(:field_marks).bind(self).call { |*args| yield(*args) } if @house
        return if n.nil? || battle_key
        x,y=waypoint || cue.spawn || [hero.x,hero.y]
        who=local_npc
        if who!=role && (waypoint || n==0) && (who.to_s!=pet.id || script.key=='1998')
          id=who==:copy ? 'meowth' : who.to_s
          u,v,_,place=speaker_mark(who,x,y)
          over_water=place==:pool || (script.key=='1999' && who==:lugia)
          behaviour=place==:altar ? :altar : (over_water ? :water : :stand)
          yield :speaker,id,u,v,!Contacts::RADII.key?(id),behaviour
        end
        list=Stories::EXTRA.dig(script.key,n) || []
        list.each_with_index do |other,i|
          next if other==:red && script.key=='twin' && n==1 && (!event || page.to_i<4)
          next if other==:celebi && pet.id=='celebi'
          dx,dy=if script.key=='1999' && n==2
            [[-6.2,0.5],[7.0,0.6],[-5.8,-5.4]].fetch(i)
          else
            [[-4.6,-0.74],[4.6,-0.74],[-7.2,-0.21],[7.2,-0.21],[-2.92,0.13],[2.95,0.15]].fetch(i)
          end
          behaviour=script.key=='1999' && n==2 ? :water : :stand
          yield [:witness,i],other.to_s,x+dx,y+dy,!Contacts::RADII.key?(other.to_s),behaviour
        end
      end
    end
  end
end
