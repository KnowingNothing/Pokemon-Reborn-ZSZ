module Azure
  module City
    class Run
      def grass_at(x,y)
        z=City.area(x,y)
        return unless GRASS.key?(z)
        ox,oy=City.origin(z)
        a,b=(x-ox).floor,(y-oy).floor
        GRASS[z].find { |l,t,r,d| a.between?(l,r) && b.between?(t,d) }
      end

      # A nest is invisible and has no collision until the team stirs that
      # particular patch. Keep it in play while the party is in pursuit.
      def concealed?(a)
        return false if a.trial || a.aggro || a.down || !a.home
        patch=grass_at(*a.home)
        return false unless patch
        return false if @stirred && @stirred[a].to_f>time
        true
      end

      def brush_tick
        return unless GRASS.key?(zone)
        @brushed ||= {}
        @stirred ||= {}
        [hero,pet].each do |actor|
          patch=grass_at(actor.x,actor.y)
          step=patch && [actor.x.floor,actor.y.floor,zone]
          next if step==@brushed[actor.side]
          @brushed[actor.side]=step
          next unless patch
          emit(:rustle,actor.x,actor.y,0.44)
          next if battle? || battle_key
          hidden=wild.find do |a|
            a.home && City.area(*a.home)==zone && patch.equal?(grass_at(*a.home)) &&
              concealed?(a) && a.distance(actor)<5.3 && world.sight?(actor.x,actor.y,a)
          end
          next unless hidden
          @stirred[hidden]=time+12
          hidden.aggro=true
          hidden.ready=time+0.95
          hidden.express(:alarm,time)
          @walking=@wanted=nil
          refresh
          emit(:rustle,hidden.x,hidden.y,0.6)
          emit(:text,hidden.x,hidden.y-1,0.82,text:'!',color:0xffdc72)
          say("草丛里钻出一只#{hidden.name}！",2.3)
        end
      end

      def trail_caches
        CACHES.fetch(zone,[]).reject { |(x,y),*| opened.include?(y*world.width+x) }
      end
      def nearby_cache
        trail_caches.find { |xy,*| hero.at(*xy)<1.9 && world.walk_segment?(hero.x,hero.y,*xy) }
      end
      def inspect_cache
        xy,kind,_,text=nearby_cache
        return unless xy
        @opened<<xy[1]*world.width+xy[0]
        reward=case kind
        when 'heal' then @potions+=2; '伤药 ×2'
        when 'ball' then @balls+=2; '精灵球 ×2'
        when 'stone' then @training['credits']+=3; '研究点 ×3'
        end
        emit(:switch,*xy,0.9,color:0x86eed9)
        sound('Heal Bell')
        say("#{text}　#{reward}",6)
        @saving=true
      end
    end
  end
end
