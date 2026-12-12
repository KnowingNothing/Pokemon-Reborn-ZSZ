module Azure
  module City
    module PointWalking
      attr_reader :walking
      def approach(id,xy)
        if walk_to(*xy)
          @wanted=[id,xy]
        end
      end
      def walk_to(x,y)
        @wanted=@walking=nil
        hero.contact_path=hero.plan_after=nil
        return false if battle? || event
        dest=world.nearest(x,y)
        return false unless dest && world.zone(*dest)==zone
        path=route_for(hero,dest)
        return false unless path
        @walking=simplify_route(hero,path)
        @walking_goal=dest
        @walk_retry=nil
        true
      end
      def advance_trainer(dt,dx,dy,run)
        walking ? advance_walker(dt,run) : super
      end
      def advance_walker(dt,run)
        x,y=walking.first
        length=[hero.at(x,y),dt*speed(hero)*(run ? 6.8 : 4.5)].min
        moved=move(hero,x-hero.x,y-hero.y,length)
        walking.shift if hero.at(x,y)<0.025
        if walking.empty?
          @walking=nil
        elsif length>0.01 && moved<length*0.20
          @walk_retry ||= time
          if time>=@walk_retry
            path=route_for(hero,@walking_goal)
            if path
              @walking=simplify_route(hero,path)
              @walk_retry=time+0.35
            else
              @walking=nil
            end
          end
        end
        moved
      end
    end

    class Run
      include PointWalking
      attr_reader :marker,:paths,:entered,:mapped
      attr_accessor :guided
      def load_map(state)
        @guided=false
        @paths={}
        @mapped=0
        return unless state
        chart=state['chart']
        unless chart
          # Read the old slots without rewriting them. Preserve tasks, party,
          # choices and region. An old conversation resumes at its new venue.
          z=City.legacy_area(state.fetch('x'),state.fetch('y'))
          xy=event && ![:train,:brake,:crash].include?(event) ? location(event) : LOC[z]
          state=state.merge('x'=>xy[0].to_f,'y'=>xy[1].to_f)
          @migrated=true
          return state
        end
        raise '无法识别地区地图' unless chart.fetch('v')==1
        @paths=chart.fetch('paths').dup
        valid=@paths.all? do |s,tiles|
          z=s.to_i;w,h=City.size(z)
          z.to_s==s && City.district?(z) &&
            tiles.size==w*h && /\A[01]*\z/.match?(tiles)
        end
        raise '无法识别探索记录' unless valid
        berth=chart['mooring']
        @mooring=berth if berth.is_a?(Array) && berth.size==2 &&
          berth.all? { |c| c.is_a?(Numeric) && c.finite? && c.between?(0,320) } &&
          City.district?(City.area(*berth)) && ![17,18].include?(City.area(*berth))
        @guided=chart['guided']==true
        xy=chart['marker']
        @marker=xy if xy.is_a?(Array) && xy.size==2 && xy.all? { |u| u.is_a?(Integer) } &&
                      City.district?(City.area(*xy))
        state
      end
      def survey
        z=zone
        ox,oy=City.origin(z)
        u,v=hero.x.round-ox,hero.y.round-oy
        return if @last_tile==[z,u,v]
        @last_tile=[z,u,v]
        w,h=City.size(z)
        cells=@paths[z.to_s]||='0'*(w*h)
        (v-6..v+6).each do |j|
          next unless j>=0 && j<h
          (u-6..u+6).each do |i|
            next unless i>=0 && i<w && (i-u)**2+(j-v)**2<=36
            next if cells.getbyte(j*w+i)==49
            cells.setbyte(j*w+i,49)
            @mapped+=1
          end
        end
      end
      def seen?(z,xy)
        area=paths[z.to_s]
        x,y=City.origin(z)
        !!(area && area.getbyte((xy[1]-y)*City.size(z)[0]+xy[0]-x)==49)
      end
      def routes(z=zone); GATES[z]; end
      def barrier(z,dest)
        return '塔下的门还没打开。去码头读家书，再去听南音。' if dest==18 && !done?(:banyan)
        return '护送居民期间不能离开重生市。' if dest==17 && step==:quay
        return '旧线入口封闭，等学校查明路线后再来。' if dest==8 && !done?(:arch)
        if dest==15 && ready_keys!=3
          return "三线校时仪  #{ready_keys} / 3。去北货场、潮汐岛和森林寻找停摆的钟。"
        end
        if ((z==0 && dest==4) || (z==4 && dest==0)) && !done?(:ferryman)
          return '渡口停航。灯塔守望人知道怎样找回领航的宝可梦。'
        end
      end
      def next_exit
        finish=world.zone(*destination)
        key=[zone,finish,done?(:arch),ready_keys,done?(:ferryman),done?(:banyan),step==:quay]
        return @via if @route_key==key
        @via=nil;@route_key=key
        return if finish==zone
        queue=[zone];prior={zone=>zone}
        queue.each do |s|
          routes(s).each_key do |z|
            next if prior.key?(z) || barrier(s,z)
            prior[z]=s==zone ? z : prior[s]
            return @via=prior[z] if z==finish
            queue<<z
          end
        end
        nil
      end
      def waypoint
        next_exit ? routes.fetch(next_exit) : destination
      end
      def portal?; !!next_exit; end
      def destination; marker || (pin ? LOC[pin] : location(current)); end
      def clear_marker; @marker=@pin=nil; end
      def mark_destination(z,xy=nil)
        clear_marker
        @pin=z
        @marker=xy.dup if xy
        @guided=true
        @saving=true
      end
      def entry_name(dest)
        return '塔下的门' if dest==18
        return '乘回潮去泉州' if dest==17 && zone==4
        return '回珊瑚港' if dest==4 && zone==17
        return '旧拱门' if dest==8
        return '林中的门' if dest==15 && !beacons.include?(15)
        return '搭船去潮汐岛' if dest==10
        return '返回珊瑚港' if zone==10
        return '渡湖去'+DISTRICTS[dest] if [0,4].include?(zone) && [0,4].include?(dest)
        return '攀登风脊' if dest==16
        (OUTER[dest] ? '进入' : '前往')+DISTRICTS.fetch(dest)
      end
      def crossing(to)
        locked=barrier(zone,to)
        return say(locked,4) if locked
        @mooring=[hero.x,hero.y] if to==17 && !abroad?
        @mooring=nil unless [17,18].include?(to)
        clear_marker if (abroad? != [17,18].include?(to)) && pin && pin!=to
        x,y=GATES[to].fetch(zone)
        pet.form=pet.aqua_until=nil;@form_used=false
        # Crossing to a neighbour is walking. No supply or health reset.
        @wild.each { |w| reset_wild(w) if w.aggro }
        @ground.clear;@fx.clear;@focus=nil
        move_party(x,y)
        hero.face(LOC[to][0]-x,LOC[to][1]-y)
        stage_escort if escort
        @entered=time;@saving=true
        discover
      end
      def can_travel?(i)
        REGION.key?(i) && beacons.include?(i) && !battle? && !battle_key && step!=:quay
      end
      def travel(i)
        return false unless can_travel?(i)
        land(i);clear_marker
        say("已抵达#{STOPS[i]}，队伍已休整。")
        true
      end
      def land(i)
        super
        @wanted=@walking=@battle_key=@ally=@surge=nil
        @mooring=nil unless [17,18].include?(i)
        @entered=time
        stage_escort if step==:quay
        discover
      end
      def move_party(x,y)
        @wanted=@walking=nil
        spot=world.nearest(x,y) || LOC.fetch(world.zone(x,y))
        hero.x,hero.y=spot.map(&:to_f)
        together;reset_camera;refresh
      end
      def discover
        survey
        unless beacons.include?(zone)
          @beacons<<zone
          @saving=true
          @entered=time
        end
        if pin && hero.at(*destination)<1.35
          clear_marker; say('已抵达标记处。')
        end
      end
      def objective_text
        return '自由探索或接取街坊委托' if free?
        return '击退对手，注意红色预警' if battle_key
        pin ? (marker ? '前往自选标记' : "前往#{STOPS[pin]}") : objective
      end
      def station
        return if battle_key
        return :trail_cache if nearby_cache
        contacts=([current]+targets).compact.uniq
        p=contacts.find { |id| hero.at(*location(id))<2.16 }
        return p if p
        key=sites.find { |k| hero.at(*POINT[k])<2.16 }
        return landmark_id(key) if key
        # A resident may have stepped aside since the objective was marked.
        # F also works from the free side of their current position.
        p=contacts.find { |id| beside_cast?([:contact,id]) }
        return p if p
        key=sites.find { |id| beside_cast?([:site,id]) }
        return landmark_id(key) if key
        routes.each { |dest,xy| return dest if hero.at(*xy)<2.26 }
        nil
      end
      def beside_cast?(tag)
        body=field_cast[tag]
        body && hero.distance(body)<=hero.contact_radius+body.contact_radius+0.68 &&
          world.sight?(hero.x,hero.y,body)
      end
      def instruction(id)
        return '调查'+nearby_cache[2] if id==:trail_cache && nearby_cache
        return entry_name(id) if id.is_a?(Integer)
        return '查看踏板说明' if PADS.key?(id)
        return '重新挑战' if WAVES.key?(id) && done?(id)
        return SITES[BEATS[id][1]][0] if EXTRA_BEATS.key?(id)
        BEATS[id][3]
      end
      def interact
        id=station
        return if !id || event || battle?
        if id.is_a?(Integer)
          crossing(id)
        elsif id==:trail_cache
          inspect_cache
        elsif done?(id) && WAVES.key?(id)
          contest(id)
        else
          begin_event(id)
        end
      end
      # Even in the packed grid only actors in this room participate.
      def active_wild?(a)
        super && world.zone(a.x,a.y)==zone && !concealed?(a)
      end
    end
  end
end
