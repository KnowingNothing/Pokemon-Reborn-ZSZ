module Azure
  module City
    class Grid < World
      def repair(record)
        @props.each do |x,y,i,_|
          next unless i==17 || (i==20 && x<45)
          @solid[y][x]=record.key?(i==17 ? 'uplink' : 'home') ? '0' : '1'
        end
        @goal=nil
      end
      # Reverse breadth-first search once per destination. Start at any cell
      # without recomputing a city-sized path each time the player moves.
      def trail(a,cell,count)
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
      def nearest(x,y)
        return [x,y] if walk?(x,y)
        cells=[]
        (y.round-4..y.round+4).each do |v|
          (x.round-4..x.round+4).each { |u| cells<<[u,v] if open?(u,v) }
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
        @step=@event=:train
        @task=@page=0
        @charge=0.0
        if state
          c=state.fetch('story')
          @record=c.fetch('record')
          @step=c.fetch('step').to_sym
          @event=c['event'] && c['event'].to_sym
          @page=c.fetch('page',0)
          @task=c.fetch('task',0)
          valid=@record.is_a?(Hash) && @record.all? do |k,v|
            node=SCRIPT[k.to_sym]
            node && v.is_a?(Integer) && v.between?(0,[0,node[:options].length-1].max)
          end
          raise '城市存档中的章节无效' unless valid && BEATS.key?(@step) && (!@event || SCRIPT.key?(@event)) &&
            @page.is_a?(Integer) && @page>=0 && [0,1,2].include?(@task)
        end
        world.repair(@record)
        super
        @pin=nil unless state
        if state && state['story']['battle']
          supply
          say('未完成的交战可以重新挑战。体力和道具已补给。')
        end
        stage_escort if step==:quay
      end
      def snapshot
        super.merge(story:{step:step.to_s,event:event && event.to_s,page:page,
                           task:task,record:record.dup,battle:!!battle_key})
      end
      def required_ids; done?(:hall) ? super : ["pikachu"]; end
      def city?; true; end
      def pool(z); WILD[z]; end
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
        @pin=nil; @task=i; @saving=true
      end
      def story_goal
        if done?(:home) && done?(step) && !done?(:bridge)
          :bridge
        else
          step
        end
      end
      def current; battle_key || side(task) || story_goal; end
      def free?; task==0 && !pin && done?(:home) && done?(step) && done?(:bridge) && !battle_key; end
      def chapter; CHAPTERS[BEATS[step][0]]; end
      def objective; BEATS[current][3]; end
      def destination; pin ? LOC[pin] : location(current); end
      def portal?
        (world.zone(*destination)==8)!=(zone==8)
      end
      def waypoint
        portal? ? POINT[zone==8 ? :entrance : :arch] : destination
      end
      def objective_text
        return '自由探索或接取街坊委托' if free?
        return '击退对手，注意红色预警' if battle_key
        return zone==8 ? '先从西侧楼梯返回地面' : '先从旧拱门进入地下' if portal?
        pin ? "前往#{STOPS[pin]}" : objective
      end
      def evidence
        EVIDENCE.map { |k,v| (v.is_a?(Array) ? v[record[k.to_s]] : v) if done?(k) }.compact
      end
      def targets
        list=[step,side(1),side(2),:doctor,done?(:uplink) ? :flowers1 : :flowers0]
        list<< (done?(:home) ? (record['broadcast']==0 ? :report0 : :report1) : :porter)
        list<<:bridge if done?(:home)
        list<<:local unless side(2)==:short
        list<<:diner unless side(2)==:light
        list.compact.uniq
      end
      def station
        return nil if battle_key
        ([current]+targets).uniq.each do |id|
          return id if hero.at(*location(id))<2.22
        end
        return :descend if done?(:arch) && hero.at(*POINT[:arch])<2.4
        return :ascend if hero.at(*POINT[:entrance])<2.5
        world.each_prop(hero.x,hero.y,3) do |x,y,i,_|
          return :aid if i==12 && hero.at(x,y)<2.8
        end
        nil
      end
      def instruction(id)
        return '治疗与补给' if id==:aid
        return '返回地面' if id==:ascend
        return '走下旧楼梯' if id==:descend
        return '查看踏板说明' if PADS.key?(id)
        return '重新挑战' if WAVES.key?(id) && done?(id)
        BEATS[id][3]
      end
      def begin_event(key)
        @event=key
        @page=0
        @saving=true
        @note=nil
      end
      def interact
        id=station
        return if !id || event || battle?
        case id
        when :descend then land(8)
        when :ascend then land(0);move_party(*POINT[:arch])
        when :aid then supply;say('已恢复体力，补足伤药和精灵球。')
        else
          if done?(id) && WAVES.key?(id)
            contest(id)
          else
            begin_event(id)
          end
        end
      end
      def can_travel?(i)
        beacons.include?(i) && !battle? && !battle_key && step!=:quay
      end
      def travel(i)
        return false unless can_travel?(i)
        land(i)
        @pin=nil
        say("已抵达#{STOPS[i]}，队伍已休整。")
        true
      end
      def land(i)
        super
        @battle_key=@ally=@surge=nil
        stage_escort if step==:quay
      end
      def move_party(x,y)
        hero.x,hero.y=x.to_f,y.to_f
        together;reset_camera;refresh
      end
      def discover
        if !beacons.include?(zone)
          @beacons<<zone
          @saving=true
          say("#{region}   ·   已开通#{STOPS[zone]}站",1.9)
        end
        if pin && hero.at(*LOC[pin])<2
          @pin=nil; say('已抵达，恢复任务指引。')
        end
      end
      def stage_escort
        @escort=Actor.new('luo',hero.x,hero.y,1,:trainer)
      end
      def follow_escort(dt)
        if escort.distance(hero)>5.8
          escort.x,escort.y=world.nearest(hero.x,hero.y+1.6)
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
        @record[id.to_s]=pick
        @event=nil; @page=0; @saving=true
        if WAVES.key?(id) && (id!=:cain || pick==0)
          contest(id)
          return
        end
        next_id=BEATS[id][4]
        auto=false
        case id
        when :train,:brake,:shelter then auto=true
        when :case then next_id=pick==0 ? :clinic : :depot
        when :clinic then @potions+=3
        when :depot then @balls+=3
        when :hall
          required_ids.each { |id| @bag[id] ||= max_hp(id) }
          @swap_at=0; swap(SPECIES.keys[pick]); supply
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
          set_step(BEATS[step][4])
          @charge=0; @post=nil; @manual=0
          sound('Heal Bell')
          emit(:switch,hero.x,hero.y,0.8,color:0x86ffe0)
        end
      end
      def tick(dt,keys={})
        return if event
        @was_fighting=battle_key
        super
        if @was_fighting && battle_key.nil?
          say('救援队把你们送回车站。进度保留，可以回到原地再试。',4)
        elsif @note && @note.start_with?('营地救援队')
          say('已回到景观车站，队伍体力已恢复。',3.5)
        end
        follow_escort(dt) if escort
        pad_tick(dt) if PADS.key?(step) && !event && !battle?
        battle_tick(dt) if battle_key
        if [hero.hp,pet.hp].min<=0
          land(0)
          say('已回到景观车站，队伍体力已恢复。')
        end
      end
    end
  end
end
