require_relative 'memory'

module Azure
  module City
    class Guest < Actor
      def name; (Stories::MON[id] || SPECIES.fetch(id))[0]; end
      def type; (Stories::MON[id] || SPECIES.fetch(id))[1]; end
    end

    # Same collision, independently controlled actors, item and move clocks
    # as the main game. The continuing itinerary carries the city party and its equipment.
    class Reel < Run
      attr_reader :owner,:script,:n,:pick,:known,:kind,:pair,:pattern,:count,:lit,:wave,:finished
      def initialize(parent,key,power={})
        @script=Stories::ALL.fetch(key)
        raise '还缺一段证词' unless parent.missing(script).empty?
        @owner=parent
        @street_grid=parent.world;@doors={}
        @visits=parent.album.fetch('houses',{}).fetch(key,{}).dup
        @local_houses={}
        @record={}
        Game.instance_method(:initialize).bind(self).call(parent.world,power)
        @music,@contours,@avatar=parent.music,parent.contours,parent.avatar
        @pin=nil
        @xp=itinerary? ? parent.xp : 160
        if itinerary?
          hero.hp=parent.hero.hp
          @training=parent.training
          @bag=parent.bag.merge(parent.pet.id=>parent.pet.hp)
          @potions,@balls=parent.potions,parent.balls
        end
        pending=parent.pending[key]
        @n,@pick,@known=pending ? pending.values_at('act','pick','known') : [0,0,parent.testimony]
        @entry_pet=itinerary? ? parent.pet.id : (pending && pending['pet']) || parent.pet.id
        enter(pending)
        if pending && pending['inside']
          data=pending['inside']
          home=street_addresses.find { |h| h.id==data['id'] }
          enter_house(home,data['xy']) if home
        end
      end
      def cue; script.cues.fetch(n); end
      def waypoint; cue.spot; end
      # Some episodes use the same meadow for a different region or era.
      # Keep the physical doorway, with testimony from that episode alone.
      def street_addresses
        base=STREETS.fetch(zone,[])
        return base if base.empty?
        @local_houses[[zone,cue.place]] ||= base.map do |h|
          next h if [19,28].include?(zone) && cue.place.include?('真新镇')
          room=h.dup
          room.title=cue.place.split('·').first.strip+' · '+(zone==19 ? '林间驿舍' : h.title)
          if zone==19
            room.resident='守驿人'
            room.clue='一本受潮的交班簿，两个不同的笔迹都写下了同一个铃声。'
            room.account='那天第一个避雨的人替后来者擦干了凳子。最后一个离开的人回头摇了铃，我们才知道整条路已经平安。'
          end
          room
        end
      end
      def itinerary?; %w[return_rift return_train].include?(script.key); end
      def dual_plane?; script.key=='return_train' && (kind=='planes' || kind=='fight'); end
      def plane; @plane||0; end
      def role; dual_plane? ? [:lin,:zhou][plane] : cue.role; end
      def turn_plane
        return false unless dual_plane? && !event
        @plane_pos[plane]=[hero.x,hero.y]
        @plane=1-plane
        move_party(*@plane_pos[@plane])
        hero.immune=time+0.30
        sound('Healing Pulse');@saving=true
        true
      end
      def campaign?; itinerary?; end
      def count_item(key)
        return 1 if key=='sketch' && script.key=='return_rift' && n>2
        return owner.count_item(key) if itinerary? && (Satchel::ITEMS.fetch(key)[0]==3 || key=='scarf')
        super
      end
      def guest
        return @carried || @entry_pet if itinerary?
        case cue.pet
        when 'starter'
          return 'lapras' if script.key!='red' && !known.key?('red')
          Stories::STARTERS.fetch(script.key=='red' ? pick : known.fetch('red',0))
        when 'partner' then @entry_pet
        else cue.pet
        end
      end
      def local_npc
        cue.npc
      end
      def self.lines(cue,known,pick)
        context=known.merge('choice'=>pick)
        cue.lines.select { |_,_,cond| Stories.match?(cond,context) }
      end
      def lines; Reel.lines(cue,known,pick); end
      def enter(save=nil)
        clear_actions
        fresh=cue.spawn || !@pet.is_a?(Guest)
        here=cue.spawn || [hero.x,hero.y]
        if save
          saved=save.fetch('xy')
          # The challenger town previously shared district 20 with the gym.
          if cue.z==28 && world.zone(*saved)==20
            saved=saved.zip(City.origin(28),City.origin(20)).map { |v,a,b| v+a-b }
          end
          here=world.nearest(*saved) || here if world.zone(*saved)==cue.z
        end
        here=script.cues.take(n+1).reverse.find(&:spawn).spawn if world.zone(*here)!=cue.z
        @page=0
        @pair=@lit=@event=@post=@focus=@locked=@battle_key=@walking=@wanted=@won_at=nil
        @wave=@count=0
        @charge=0.0
        @wild.clear; @near.clear; @ground.clear
        @auto=false if !@pet.is_a?(Guest)
        if fresh || guest!=pet.id
          bag[pet.id]=pet.hp if itinerary? && pet.is_a?(Guest)
          @pet=Guest.new(guest,*here,156,:party)
          if itinerary?
            pet.max=max_hp(guest)
            pet.hp=bag.fetch(guest,pet.max)
          else
            @bag={guest=>pet.hp}
          end
          @fx.clear
          move_party(*here)
          @entered=time
        end
        @manual=0
        unless itinerary?
          hero.hp=hero.max;pet.hp=pet.max
        end
        @potions=4 unless itinerary?
        @clocks.clear; @item_at=@dodge_at=0
        @kind,@pattern=cue.action.split(':',2)
        if dual_plane?
          @plane=save ? save.fetch('plane',0) : 0
          @plane_pos=save && save['plane_pos'] || [[hero.x,hero.y],[hero.x,hero.y]]
          @runes=save && save['runes'] || []
          @pair=pair_cell if kind=='planes'
        end
        @pair=pair_cell if kind=='duo'
        if waypoint && fresh
          hero.face(waypoint[0]-hero.x,waypoint[1]-hero.y)
          pet.dir=hero.dir
        end
        if kind=='.' || (save && save['spoken'])
          speak
          @page=save['page'].clamp(0,lines.size-1) if save
        elsif save && save['fighting']
          say('从交战前接续。靠近光圈按 F 再试。',3)
        end
        @saving=true
      end
      def pair_cell
        x,y=waypoint
        [[3,0],[-3,0],[0,3],[0,-3]].map { |a,b| [x+a,y+b] }.find do |u,v|
          clear_walk?(x,y,u,v)
        end || raise("无法站位 #{script.key} #{n}")
      end
      def snapshot
        owner.contours=contours
        owner.receive_journey_party(self) if itinerary?
        owner.pending[script.key]={
          'act'=>n,'pick'=>pick,'known'=>known,'page'=>page,'xy'=>[hero.x,hero.y],
          'spoken'=>!event.nil?,'fighting'=>!!battle_key,'pet'=>@entry_pet
        } unless finished
        if !finished && dual_plane?
          owner.pending[script.key].merge!('plane'=>plane,'plane_pos'=>@plane_pos,'runes'=>@runes)
        end
        if !finished && house
          owner.pending[script.key]['xy']=@threshold
          owner.pending[script.key]['inside']={'id'=>house.id,'xy'=>[hero.x,hero.y]}
        end
        (owner.album['houses']||={})[script.key]=visits.dup unless visits.empty?
        owner.snapshot
      end
      def speak
        @lit=@wanted=@walking=nil
        @battle_key=@focus=@locked=nil
        @wild.clear; refresh
        @event=:reel
        @saving=true
        @note=nil
      end
      def complete(choice=0)
        return unless event && !finished
        if !cue.options.empty?
          raise '无效的选项' unless choice.between?(0,cue.options.length-1)
          @pick=choice
        end
        if itinerary? && %w[fight planes].include?(kind)
          train_battle
        end
        if n+1==script.cues.size
          # Freeze actual words, not just unlock flags. Later edits, replays
          # and other witnesses cannot retroactively rewrite this testimony.
          key=script.key
          archive=script.cues.map do |beat|
            body=Reel.lines(beat,known,pick).map { |who,t| [who.to_s,t] }
            body<<['-', '当时选择了「'+beat.options[pick]+'」'] unless beat.options.empty?
            [beat.place,body]
          end
          owner.receive_journey_party(self) if itinerary?
          owner.endings[key] ||= {'pick'=>pick,'known'=>known,'words'=>archive}
          owner.pending.delete(key)
          @event=nil; @finished=true
          owner.sound('Heal Bell')
        else
          @n+=1
          enter
        end
      end
      def station
        return super if house
        target=kind=='planes' && plane==1 ? pair : waypoint
        !event && !battle_key && target && hero.at(*target)<=1.62
      end
      def discover; end
      def capture; end
      def recruitable?(_a); false; end
      def swap(id=nil)
        return false unless itinerary?
        changed=Game.instance_method(:swap).bind(self).call(id)
        @carried=pet.id if changed
        changed
      end
      def travel(_i); false; end
      def land(_i); @fallen=true; end
      def interact
        return if lit || battle_key
        return walk_to(*(kind=='planes' && plane==1 ? pair : waypoint)) unless station
        case kind
        when 'planes'
          return if @runes.include?(plane)
          @runes<<plane
          sound('Heal Bell');@saving=true
          @runes.size==2 ? illuminate : say('这面的桥已架好。按 C 换到另一面，再到光纹前按 F。',4)
        when 'meet' then speak
        when 'fight' then fight
        when 'duo'
          walk_to(*waypoint)
          unless order(*pair)
            together
            order(*pair)
          end
        when 'cast' then skill(0)
        when 'hold' then walk_to(*waypoint)
        end
      end
      def skill(slot)
        return false if lit || event || (kind=='song' && station)
        if kind=='cast' && station && pet.at(*waypoint)<4.1
          target=Guest.new('eevee',*waypoint,1,:ally)
          return false if cooldown(slot)>0 || !world.sight?(pet.x,pet.y,target)
          previous=@focus
          @focus=target
          begin
            fired=accept_move(slot)
            @windups.last[:cue]=n if fired
            return fired
          ensure
            @focus=previous
          end
        end
        Game.instance_method(:skill).bind(self).call(slot)
      end
      def resolve(source,area)
        super
        illuminate if area[:cue]==n && !lit && !event && station
      end
      def fight
        ids=pattern=='blue' ? ['pidgeot','alakazam','rhydon']+Stories::RIVALS.fetch(pick).split('+') : pattern.split(',')
        together if pet.distance(hero)>4.4 || !world.sight?(hero.x,hero.y,pet)
        @rounds=ids
        @battle_key=:reel
        @walking=@wanted=nil
        spawn
      end
      def spawn
        @won_at=nil
        @squad=@rounds[wave].split('+').each_with_index.map do |id,i|
          x,y=world.nearest(hero.x.round+(i==0 ? 3 : -3),hero.y.round-1) || waypoint
          w=Guest.new(id,x,y,(@rounds.size>3 ? 74 : 124),:wild)
          w.aggro=true; w.trial=:reel; w.ready=time+1.5+i
          emit(:switch,x,y,0.66,color:TYPES[w.type][1])
          w
        end
        @wild=@squad.dup
        refresh
      end
      def rounds; @rounds.length; end
      def illuminate
        @lit=time+0.65
        emit(:switch,*waypoint,0.8,color:0xfadd88)
        sound('Heal Bell')
      end
      def rhythm(i)
        return unless station && kind=='song' && !lit
        if pattern[count]=="JKL"[i]
          @count+=1
          illuminate if count==pattern.length
        else
          @count=0
          say('从第一拍接。慢一点也行。',1.3)
        end
      end
      def tick(dt,k={})
        return room_tick(dt,k) if house
        return if event || finished
        @walking=nil if (k[:walk] && k[:walk]!=[0,0]) || k[:dodge]
        if k[:follow_gap] && kind=='cast' && station
          # A large companion can still reach the seal from its resting spot.
          k=k.merge(follow_gap:[k[:follow_gap],3.9-hero.at(*waypoint)].min)
        end
        Game.instance_method(:tick).bind(self).call(dt,k)
        return if event
        if @fallen || (battle_key && wild.any? { |w| (w.down && w.hp>0) || w.distance(hero)>19 })
          @fallen=false
          hero.hp=hero.max;pet.hp=pet.max
          bag[pet.id]=pet.hp if itinerary?
          move_party(*waypoint)
          enter
          say('时间倒回了交战前。体力已恢复，靠近光圈按 F 重试。',3.2)
        elsif battle_key
          if @won_at && time-@won_at>=0.52
            @wave+=1
            wave==rounds ? speak : spawn
          end
        elsif lit
          speak if time>=lit
        elsif kind=='duo'
          @charge=hero.at(*waypoint)<0.9 && pet.at(*pair)<0.9 ? charge+dt : 0.0
          illuminate if charge>=1.1
        elsif kind=='hold'
          @charge=hero.at(*waypoint)<1.3 ? charge+dt : 0.0
          if charge>0.76
            @count+=1; @charge=0.0
            damage(hero,10)
            sound('Quick Attack')
            emit(:switch,*waypoint,0.54,color:0xffa879)
            illuminate if count==3
          end
        end
      end
    end
  end
end
