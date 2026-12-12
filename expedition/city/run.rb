module Azure
  module City
    class Grid < World
      # Story changes clear the narrow past the greenhouse. There is always
      # a longer path through the lower square.
      ROOTS=[418,428].flat_map { |u| [190,200,210].map { |v| City.position(3,u,v) } }
      Position=Struct.new(:x,:y)
      def walk?(x,y)
        z=zone(x,y)
        return false unless @packed_surfaces && @packed_surfaces.key?(z.to_s)
        @surface_pixels ||= {}
        pixels=@surface_pixels[z] ||= Zlib.inflate(Base64.decode64(@packed_surfaces.fetch(z.to_s)))
        if @roots_closed && z==3 && ROOTS.include?([x.round,y.round])
          return false
        end
        ox,oy=City.origin(z); scale=City.scale(z)
        Surface.foot?(pixels,(x-ox)*scale,(y-oy)*scale)
      end
      def reach(x,y,dx,dy,length)
        z=zone(x,y)
        return 0.0 unless @packed_surfaces.key?(z.to_s)
        @surface_pixels ||= {}
        mask=@surface_pixels[z] ||= Zlib.inflate(Base64.decode64(@packed_surfaces.fetch(z.to_s)))
        ox,oy=City.origin(z); cell=City.scale(z)
        steps=(length*cell).ceil
        return length if steps==0
        (1..steps).each do |i|
          d=length*i/steps; u=x+d*dx; v=y+d*dy
          px=((u-ox)*cell).round; py=((v-oy)*cell).round
          return length*(i-1)/steps if !px.between?(0,719) || !py.between?(0,479) ||
            mask.getbyte(py*720+px)!=1 || (@roots_closed && z==3 && ROOTS.include?([u.round,v.round]))
        end
        length
      end
      def passable_edge?(x,y,u,v)
        @edges ||= {}
        a=x+y*width;b=u+v*width;key=[a,b].min*width*height+[a,b].max
        return @edges[key] if @edges.key?(key)
        @edges[key]=(0..10).all? do |i|
          t=i/10.0
          # Steering can stop a fraction of a cell off a navigation waypoint.
          # Reserve one painted pixel on each side of the planned segment.
          px=x+(u-x)*t;py=y+(v-y)*t
          walk?(px,py) && walk?(px+0.1*(v-y),py+0.1*(x-u)) && walk?(px-0.1*(v-y),py-0.1*(x-u))
        end
      end
      def repair(record)
        @roots ||= ROOTS.select { |x,y| open?(x,y) }
        @roots.each { |x,y| @solid[y][x]=record.key?('uplink') ? '0' : '1' }
        @edges=nil
        @roots_closed=!record.key?('uplink')
        @floor_spaces=nil
        @goal=nil
      end
      def zone(x,y); City.area(x,y); end
      def wet?(x,y); false; end
      # Reverse breadth-first search once per destination. Start at any cell
      # without recomputing a city-sized path each time the player moves.
      def trail(a,cell,count)
        return [] unless zone(a.x,a.y)==zone(*cell)
        unless @goal==cell
          @goal=cell
          dest=cell[0]+cell[1]*width
          @next=Array.new(width*height)
          queue=[dest];@next[dest]=dest
          dirs=[1,-width,-1,width]
          queue.each do |k|
            dirs.each do |delta|
              j=k+delta
              next unless !@next[j] && open?(j%width,j/width)
              next unless passable_edge?(k%width,k/width,j%width,j/width)
              @next[j]=k;queue<<j
            end
          end
        end
        k=a.x.round+a.y.round*width
        out=[]
        count.times do
          i=@next[k]
          break if i.nil? || i==k
          k=i
          out<<[i%width,i/width]
        end
        out
      end
      # A blocked direct pursuit sometimes has to increase its distance from
      # the target to get around a rail. Use the same graph as click-to-walk.
      def detour(x,y,tx,ty)
        return super if SETS.key?(zone(x,y))
        root=nav_anchor(x,y);goal=nav_anchor(tx,ty)
        return super unless root && goal
        toward=trail(Position.new(*root),goal,1).first
        return toward if toward && walk_segment?(x,y,*toward)
        Math.hypot(x-root[0],y-root[1])>0.04 ? root : super
      end
      def nearest(x,y)
        z=zone(x,y)
        return unless @packed_surfaces.key?(z.to_s)
        return [x,y] if walk?(x,y)
        cells=[]
        (y.round-6..y.round+6).each do |v|
          (x.round-6..x.round+6).each { |u| cells<<[u,v] if zone(u,v)==z && open?(u,v) }
        end
        cells.min_by { |u,v| (x-u)**2+(y-v)**2 }
      end
    end

    class Performer < Actor
      def info; FOES[id.to_sym] || SPECIES.fetch(id); end
      def type; info[1]; end
      def name; info[0]; end
    end

    class Run < Game
      attr_reader :step,:event,:record,:battle_key,:charge,:escort,:ally,:task
      attr_accessor :page
      def initialize(world,power={},state=nil)
        @record={}
        @step=@event=:night_message
        @task=@page=0
        @charge=0.0
        if state
          c=state.fetch('story')
          @record=c.fetch('record').dup
          legacy=!c.key?('script_version')
          raise '城市存档中的章节无效' unless @record.is_a?(Hash)
          if legacy && @record.key?('hall')
            previous=@record['hall']
            raise '城市存档中的领养选择无效' unless previous.is_a?(Integer) && previous.between?(0,3)
            @record['hall']=[3,0,1,2][previous]
          end
          @step=c.fetch('step').to_sym
          @event=c['event'] && c['event'].to_sym
          @page=c.fetch('page',0)
          if legacy && @event && CUTS.key?(@event)
            @page=0
            @event=@step=:night_message if @event==:train && @record.empty?
          end
          @task=c.fetch('task',0)
          valid=@record.is_a?(Hash) && @record.all? do |k,v|
            node=SCRIPT[k.to_sym]
            node && v.is_a?(Integer) && v.between?(0,[k=='cain' ? 1 : 0,node[:options].length-1].max)
          end
          raise '城市存档中的章节无效' unless valid && BEATS.key?(@step) && (!@event || SCRIPT.key?(@event)) &&
            @page.is_a?(Integer) && @page>=0 && [0,1,2].include?(@task)
        end
        read_album(state)
        world.repair(@record)
        state=load_map(state)
        if state && !world.walk?(state['x'],state['y'])
          z=world.zone(state['x'],state['y'])
          xy=world.nearest(state['x'],state['y']) || LOC[z] if City.district?(z)
          state=state.merge('x'=>xy[0],'y'=>xy[1]) if xy
        end
        super(world,power,state)
        clear_marker if marker && (!world.open?(*marker) || City.area(*marker)!=pin)
        survey
        say("旧档已接续，当前位置为#{STOPS[zone]}。按 M 查看新地图。",4.8) if @migrated
        @pin=nil unless state
        train('pikachu')['xp']=120 unless state
        if state && state['story']['battle']
          supply
          say('未完成的交战可以重新挑战。体力和道具已补给。')
        end
        stage_escort if step==:quay
      end
      def snapshot
        super.merge(stories:album,chart:{v:1,paths:paths.transform_values(&:dup),guided:guided,marker:marker,mooring:@mooring},
                    story:{script_version:2,flags:City.story_flags(record),step:step.to_s,event:event && event.to_s,page:page,
                           task:task,record:record.dup,battle:!!battle_key})
      end
      def required_ids
        ['pikachu',City.story_flags(record)['adoption']].compact.uniq
      end
      def city?; true; end
      def roster; SPECIES; end
      def region; DISTRICTS[zone]; end
      def scarf?; done?(:bell_done); end
      def done?(id); record.key?(id.to_s); end
      def morning?; done?(:last); end
      def ending; ENDINGS[record.fetch('broadcast',0)]; end
      def badge_count; [:volt,:canopy].count { |k| done?(k) }; end
      def location(id); POINT[BEATS.fetch(id)[1]]; end
      def side(i)
        if i==1
          return if done?(:bell_done)
          done?(:trade) ? :bell_done : done?(:bell) ? :trade : :bell
        elsif i==2
          return if done?(:light_done)
          done?(:light) ? :short : :light
        end
      end
      def track(i)
        return unless i==0 || side(i)
        clear_marker; @task=i; @saving=true
      end
      def receive_journey_party(trip)
        hero.hp=[trip.hero.hp,1].max
        @bag=trip.bag.merge(trip.pet.id=>[trip.pet.hp,1].max)
        @xp,@potions,@balls=trip.xp,trip.potions,trip.balls
        pet.id=trip.pet.id;pet.max=max_hp(pet.id);pet.hp=@bag.fetch(pet.id)
        @saving=true
      end
      def next_journey
        return unless done?(:home) && done?(step)
        return :iron_gate unless endings.key?('return_rift')
        :last_platform unless endings.key?('return_train')
      end
      def story_goal
        return next_journey if next_journey
        if done?(:home) && done?(step) && !done?(:bridge)
          :bridge
        else
          step
        end
      end
      def current; battle_key || (abroad? && tide_visit) || side(task) || story_goal; end
      def free?; !next_journey && !abroad? && task==0 && !pin && done?(:home) && done?(step) && done?(:bridge) && !battle_key; end
      def chapter
        return tide_header if abroad?
        return '第一幕 · 零号夜车' if CUTS.key?(step)
        BEATS[step][0].between?(3,7) ? '第二幕 · 根下的十三人' : CHAPTERS[BEATS[step][0]]
      end
      def objective; BEATS[current][3]; end
      def evidence
        EVIDENCE.map { |k,v| (v.is_a?(Array) ? v[record[k.to_s]] : v) if done?(k) }.compact
      end
      def targets
        return [tide_visit] if abroad?
        list=[next_journey,step,side(1),side(2),:doctor,done?(:uplink) ? :flowers1 : :flowers0]
        list<< (done?(:home) ? (record['broadcast']==0 ? :report0 : :report1) : :porter)
        list<<:bridge if done?(:home)
        list<<:local unless side(2)==:short
        list<<:diner unless side(2)==:light
        list.compact.uniq
      end
      def begin_event(key)
        clear_actions
        @wanted=@walking=nil
        @event=key
        @page=0
        @saving=true
        @note=nil
      end
      def stage_escort
        @escort=Actor.new('luo',hero.x,hero.y,1,:trainer)
        settle_contacts
      end
      def follow_escort(dt)
        return if escort.courtesy_until && time<escort.courtesy_until
        if escort.distance(hero)>5.8
          spot=world.nearest(hero.x,hero.y+1.6)
          place_clear(escort,*spot,mobile_bodies+field_cast.values) if spot
        else
          steer_to(escort,hero.x,hero.y,7.45*dt,2.15)
        end
      end
      def set_step(id,automatic=false)
        @step=id
        track(0)
        begin_event(id) if automatic
      end

      # Advance exactly once, after the *last* page. Both automatic dialogue
      # and an in-progress choice can survive an app restart.
      def complete(pick=0)
        id=event
        return unless id
        opts=SCRIPT[id][:options]
        raise '无效的选项' if !opts.empty? && !pick.between?(0,opts.size-1)
        fresh=!done?(id)
        @record[id.to_s]=pick
        @event=nil; @page=0; @saving=true
        if WAVES.key?(id) && (id!=:cain || pick==0)
          contest(id)
          return
        end
        return finish_finding(id,pick,fresh) if EXTRA_BEATS.key?(id)
        return finish_tide(id) if TIDE_BEATS.key?(id)
        next_id=BEATS[id][4]
        auto=false
        case id
        when :night_message,:train,:brake,:shelter then auto=true
        when :crash then say('歪斜信号灯旁传来了敲击声。',3)
        when :iron_gate,:last_platform
          album['itinerary']=id==:iron_gate ? 'return_rift' : 'return_train'
        when :case then next_id=pick==0 ? :clinic : :depot
        when :clinic then @potions+=3
        when :depot then @balls+=3 if fresh
        when :hall
          required_ids.each { |id| @bag[id]=max_hp(id) unless Evolution.starter_present?(id,@bag,training['evolved']) }
          id=City.story_flags(record).fetch('adoption')
          train(id)['xp']=[train(id).fetch('xp',0),120].max
          @swap_at=0; swap(id); supply
          auto=true
        when :volt
          pack['stock']['thunder']=count_item('thunder')+1 if fresh
        when :breaker,:relay
          track(0)
          say('伙伴踩青色，训练家踩金色。请同时站定一秒。')
          return
        when :slum then stage_escort
        when :quay then @escort=nil
        when :radio then next_id=pick==0 ? :answer : :retry; auto=true
        when :uplink then world.repair(record)
        when :arch then land(8);discover
        when :broadcast then next_id=pick==0 ? :east : :west
        when :last then land(0)
        when :home
          world.repair(record)
          next_id=record['broadcast']==0 ? :after0 : :after1
          sound('Heal Bell')
        when :bell,:trade then track(1)
        when :light then track(2)
        when :bell_done,:light_done
          @potions+=3 if id==:light_done
          @balls+=4 if id==:light_done
          track(0);sound('Heal Bell')
        when :doctor,:diner then supply
        end
        if next_id
          set_step(next_id,auto)
          sound('Heal Bell') if [:volt,:canopy].include?(id)
        end
      end
      def pad_tick(dt)
        endpoints=PADS.fetch(step)
        ready=pet.at(*endpoints[0])<=0.89 && hero.at(*endpoints[1])<=0.89
        @charge=ready ? charge+dt : 0.0
        if charge>=1.0
          @record[step.to_s]=0
          say(step==:breaker ? '值班室的门打开了。快去正门！' : '灯亮了。轨道尽头站着一个人。')
          set_step(BEATS[step][4],step==:breaker)
          @charge=0; @post=nil; @manual=0
          sound('Heal Bell')
          emit(:switch,hero.x,hero.y,0.8,color:0x86ffe0)
        end
      end
      def tick(dt,keys={})
        return if event || notes
        @was_fighting=battle_key
        # Click-to-walk shares the actual collision/terrain simulation.
        # Taking manual control or entering a fight stops the route.
        manual=keys[:walk] && keys[:walk]!=[0,0]
        @wanted=@walking=nil if manual || keys[:dodge] || keys[:use] || battle?
        super
        brush_tick unless event
        if @wanted && !battle? && station==@wanted.first && hero.at(*@wanted.last)<=1.6
          x,y=@wanted.last
          hero.face(x-hero.x,y-hero.y)
          @walking=nil
          interact
        end
        @wanted=nil unless @walking
        if @was_fighting && battle_key.nil? && !event
          say('救援队把你们送回车站。进度保留，可以回到原地再试。',4)
        elsif @note && @note.start_with?('营地救援队')
          say('已回到景观车站，队伍体力已恢复。',3.5)
        end
        survey
        follow_escort(dt) if escort
        pad_tick(dt) if PADS.key?(step) && !event && !battle?
        heart_tick(dt) if !event && abroad?
        battle_tick(dt) if battle_key
        if [hero.hp,pet.hp].min<=0
          land(0)
          say('已回到景观车站，队伍体力已恢复。')
        end
      end
    end
  end
end
require_relative 'travel'
require_relative 'wilds'
require_relative 'ports'
require_relative 'kanto/play'

require_relative 'houses'
require_relative 'population'

require_relative 'satchel'
