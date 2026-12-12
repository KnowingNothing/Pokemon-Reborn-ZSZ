# All durations are simulation seconds. No dependence on RGSS or on the render rate.
require_relative 'motion'
module Azure
  class Actor
    include Motion
    include BodyLanguage
    attr_reader :dir
    attr_accessor :ailment,:aqua_until,:form,:weakened_until,:x,:y,:id,:walk,:hp,:max,:immune,:hit,:lunge,:stun,:cast,
                  :ready,:aggro,:home,:trial,:down,:side,:path,:reroute,:serial
    def initialize(id,x,y,hp,side)
      @id,@x,@y,@max,@hp,@side=id,x.to_f,y.to_f,hp,hp,side
      @home=[x,y]
      @walk=@dir=@serial=0
      @immune=@hit=@lunge=@stun=@ready=@reroute=-1.0
    end
    def field_species
      return form if form
      id=='tangrowth' && trial==:park ? 'tangrowth_pulse' : id
    end
    def type; SPECIES.fetch(id)[1] unless side==:trainer; end
    def name; return Evolution::FORMS[form] if form; side==:trainer ? '训练家' : SPECIES.fetch(id)[0]; end
    def at(x,y); Math.hypot(@x-x,@y-y); end
    def distance(other); at(other.x,other.y); end
    def self.facing(dx,dy)
      dx.abs>dy.abs ? (dx<0 ? 1 : 2) : (dy<0 ? 3 : 0)
    end
    def dir=(cardinal)
      @dir=cardinal
      @heading=@axis=nil
    end
    def heading
      @heading || [0.0,-Math::PI/2,Math::PI/2,Math::PI].fetch(dir)
    end
    def face(dx,dy)
      return if dx==0 && dy==0
      @heading=Math.atan2(dx,dy)
      length=Math.hypot(dx,dy)
      @axis=[dx/length,dy/length]
      @dir=Actor.facing(dx,dy)
    end
    def forward
      return @axis if @axis && side!=:trainer
      [[0,1],[-1,0],[1,0],[0,-1]].fetch(dir)
    end
  end

  class Game
    attr_reader :world,:hero,:pet,:time,:fx,:ground,:wild,:near,:sounds,:flags,:beacons,
                :opened,:bag,:potions,:balls,:xp,:item_at,:swap_at,:dodge_at,:note,
                :note_until,:manual,:view_x,:view_y,:zoom,:focus,:saving,:locked,:post
    attr_reader :impact_time
    attr_accessor :auto,:avatar,:pin,:music,:contours

    def initialize(world, power={}, state=nil)
      @world,@power=world,power
      @time=@manual=@swap_at=@item_at=@dodge_at=@note_until=@refresh=0.0
      @potions,@balls,@xp,@avatar=6,8,0,0
      @pin=3
      @auto=false
      @music=true
      @contours=true
      @flags,@beacons,@opened=[],[0],[]
      @near,@wild,@fx,@ground,@sounds=[],[],[],[],[]
      @bag={}
      @training=new_training
      required_ids.each { |id| @bag[id]=max_hp(id) }
      @clocks=Hash.new { |h,k| h[k]=[0.0,0.0,0.0] }
      x,y=world.places.first
      @hero=Actor.new("trainer",x,y,120,:trainer)
      @pet=Actor.new("pikachu",x+1.12,y+0.12,104,:party)
      clear_actions
      world.nests.each do |u,v,seed|
        z=world.zone(u,v)
        id=seed.is_a?(String) ? seed : (seed==0 ? 'eevee' : pool(z)[seed%4])
        @wild << Actor.new(id,u,v,seed==0 ? 64 : 68+[z,6].min*6+seed.to_i%17,:wild)
      end
      restore(state) if state
      reset_camera
      refresh
    end

    def roster; ISLAND_ROSTER; end
    def required_ids; SPECIES.keys.first(4); end
    def city?; false; end
    def campaign?; false; end
    def pool(z); POOLS[z]; end
    def level; [1+xp/80,20].min; end
    def max_hp(id)
      base=104+4*(level-1)+(LEGENDS.value?(id)||%w[mew celebi latias].include?(id) ? 42 : 0)
      stages=campaign? && training ? partner_record(id).fetch('stages',0).to_i.clamp(0,2) : 0
      (base*1.25**stages).round
    end
    def zone; world.zone(hero.x,hero.y); end
    def cooldown(slot); [@clocks[pet.id][slot]-time,0.0].max; end
    def heart(id); id==pet.id ? pet.hp : @bag.fetch(id); end
    def battle?; @near.any? { |w| !w.down && w.aggro }; end
    def saved!; @saving=false; end

    def snapshot
      {v:1,x:hero.x,y:hero.y,hp:hero.hp,bag:bag.merge(pet.id=>pet.hp),
       active:pet.id,potions:potions,balls:balls,xp:xp,beacons:beacons,opened:opened,
       training:Marshal.load(Marshal.dump(training)),flags:flags,auto:auto,avatar:avatar,pin:pin,music:music,contours:contours}
    end

    def valid_state?(s)
      return false unless s.is_a?(Hash) && s['v']==1
      return false unless %w[x y].all? { |k| s[k].is_a?(Numeric) && s[k].finite? }
      return false unless %w[xp potions balls].all? { |k| s[k].is_a?(Integer) && s[k]>=0 }
      ids=world.places.each_index.select { |i| world.places[i] }
      return false unless (0...AVATARS.size).include?(s['avatar']) && s['avatar'].is_a?(Integer)
      return false unless s['pin'].nil? || (ids.include?(s['pin']) && s['pin'].is_a?(Integer))
      return false unless [true,false].include?(s['auto']) && [true,false].include?(s['music'])
      return false unless s['hp'].is_a?(Integer) && s['hp'].between?(1,hero.max)
      return false unless %w[beacons flags opened].all? { |k| s[k].is_a?(Array) && s[k].uniq==s[k] }
      bag=s['bag']
      return false unless bag.is_a?(Hash) && bag.key?(s['active']) && (bag.keys-roster.keys).empty?
      tr=s.fetch('training',new_training)
      return false unless tr.is_a?(Hash) && tr['partners'].is_a?(Hash) && tr['credits'].is_a?(Integer) && tr['credits']>=0 &&
        tr['evolved'].is_a?(Array) && tr['stones'].is_a?(Array) && (tr['stones']-Evolution::FORMS.keys).empty?
      return false unless tr['partners'].all? { |id,p| roster.key?(id) && p.is_a?(Hash) &&
        %w[xp bond steps].all? { |k| v=p.fetch(k,0); v.is_a?(Numeric) && v.finite? && v>=0 } &&
        (!p['attuned'] || (Evolution::BATTLE[id]||[]).any? { |to,_| to==p['attuned'] }) }
      return false unless required_ids.all? { |id| Evolution.starter_present?(id,bag,tr['evolved']) }
      return false unless bag.values.all? { |hp| hp.is_a?(Integer) && hp.between?(1,campaign? ? 348 : 222) }
      (s['beacons']-ids).empty? && s['beacons'].include?(0) &&
        s['flags'].all? { |i| LEGENDS.key?(i) && bag.key?(LEGENDS[i]) } &&
        s['opened'].all? { |k| k.is_a?(Integer) && k.between?(0,world.width*world.height-1) }
    end
    def restore(s)
      raise '无法识别探险进度' unless valid_state?(s)
      @xp,@avatar,@potions,@balls=s.values_at('xp','avatar','potions','balls')
      @beacons,@opened,@flags=s.values_at('beacons','opened','flags')
      @pin,@auto,@music=s.values_at('pin','auto','music')
      @contours=s.fetch('contours',true)
      @training=s.fetch('training',new_training)
      @bag=s.fetch('bag')
      hero.hp=s.fetch('hp')
      landing=world.nearest(s.fetch('x'),s.fetch('y'))
      hero.x,hero.y=landing if landing
      pet.id=s.fetch('active')
      pet.max=max_hp(pet.id)
      pet.hp=bag.fetch(pet.id)
      together
    end

    def say(line,seconds=3.1)
      @note,@note_until=line,time+seconds
    end
    def emit(kind,x,y,life,opts={})
      @fx << opts.merge(kind:kind,x:x,y:y,start:time,life:life)
    end
    def sound(s)
      @sounds << s if @sounds.size<4
    end
    def reset_camera
      @view_x,@view_y=hero.x,hero.y
      @zoom=1.0
      @velocity_x=@velocity_y=0.0
      @locked=nil
    end
    def together
      @post=nil; @manual=0
      others=mobile_bodies.reject { |b| b.equal?(pet) }
      others+=field_cast.values if @cast_key && @cast_key[0].equal?(world)
      gap=[1.0,hero.contact_radius+pet.contact_radius+0.035].max
      sides=city? ? [[-1,0],[1,0],[0,1],[0,-1]] : [[1,0],[-1,0],[0,1],[0,-1]]
      spots=sides.map { |dx,dy| [hero.x+dx*gap,hero.y+dy*gap] }.select do |x,y|
        world.walk_segment?(hero.x,hero.y,x,y) && contact_free?(pet,x,y,others)
      end
      # On arrival, keep the partner on the quiet side of a trail when there
      # is a choice. The player keeps control over starting an encounter.
      resting=wild.select { |w| !w.down && !w.aggro && w.distance(hero)<7.5 }
      spot=spots.find { |x,y| resting.none? { |w| w.at(x,y)<5.3 && world.sight?(x,y,w) } } || spots.first
      spot ||= open_contact_spot(pet,hero.x,hero.y,others)
      pet.x,pet.y=spot if spot
      pet.courtesy_until=pet.bypass_side=nil
      pet.path=pet.contact_path=nil
      pet.dir=hero.dir
    end
    def swap(id=nil)
      return false if time<@swap_at
      keys=bag.keys
      id ||= keys[(keys.index(pet.id)+1)%keys.size]
      return false unless @bag.key?(id) && pet.id!=id
      @bag[pet.id]=pet.hp
      pet.clear_expression
      pet.form=pet.aqua_until=nil
      pet.id,pet.hp,pet.max=id,bag[id],max_hp(id)
      settle_contacts
      pet.stun=pet.lunge=pet.hit=-1
      clear_actions
      @swap_at=time+0.62
      pet.immune=time+0.30 if campaign?
      emit(:switch,pet.x,pet.y,0.52,color:campaign? ? 0xf05651 : TYPES[pet.type][1])
      sound("Healing Pulse")
      @saving=true
    end

    def order(x,y)
      cell=world.nav_anchor(x,y)
      return false unless cell
      if hero.at(*cell)>6.0
        say("让伙伴在训练家身边 6 格内驻守。",1.6)
        return false
      end
      route=world.route(pet,cell,hero) && route_for(pet,cell,7)
      unless route
        say("伙伴无法到达那里，试试附近的空地。",1.6)
        return false
      end
      pet.contact_path=pet.plan_after=nil
      @post,@route,@manual=cell,route,0
      emit(:switch,*cell,0.4,color:0x79f7ef)
      true
    end
    def follow_order(dt)
      if @route.empty?
        pet.walk=0
      else
        # Skip intermediate cell centres if the final stretch is clear.
        while @route.size>1 && path_clear?(pet,pet.x,pet.y,*@route[1],nearby_bodies(pet,8))
          @route.shift
        end
        x,y=@route.first
        routed_step(pet,x,y,[pet.at(x,y),6.2*dt*speed(pet)].min)
        @route.shift if pet.at(x,y)<0.025
      end
    end

    def active_wild?(a); a.distance(hero)<24; end
    def refresh
      @near=wild.select { |w| active_wild?(w) }
      @refresh=time+0.36
      settle_contacts
    end

    # k contains simultaneous axes, held moves and one-shot actions, sampled once
    # per frame. The big map and party UI explicitly pause the simulation.
    def tick(dt,k={})
      @time+=dt
      @tick_seconds=dt
      refresh if time>=@refresh
      @fx.each do |e|
        next unless e[:kind]==:capture
        age=time-e[:start]
        count=[0.90,1.38,1.86].count { |at| age>=at }
        sound('catch_tick') if count>e.fetch(:ticks,0)
        e[:ticks]=count
        if age>=2.28 && !e[:result]
          e[:result]=true
          say(e[:success] ? "收服成功！#{e[:target].name}加入了队伍。" : "#{e[:target].name}挣脱了精灵球。")
          sound('badge') if e[:success]
        end
      end
      @fx.reject! { |f| f[:start]+f[:life]<time }
      dx,dy=k[:walk] || [0,0]
      u,v=k[:steer] || [0,0]
      swap(k[:slot]) if k[:slot]
      swap if k[:swap]
      @auto=!auto if k[:auto]
      order(*k[:post]) if k[:post]
      if u!=0 || v!=0
        @post=nil; @manual=time+1.5
      end
      if @greeting && (dx!=0 || dy!=0 || u!=0 || v!=0 || battle? || [:dodge,:use,:heal,:throw,:post,:recall,0,1,2].any? { |action| k[action] })
        @greeting=nil
        [hero,pet].each { |a| a.clear_motion if a.motion && a.motion.clip==:greet }
      end
      greet_partner(k[:greet]) if k[:greet]
      if k[:recall]
        @manual=0; @post=nil; @locked=nil
        pet.path=pet.contact_path=pet.plan_after=nil
      end
      if k[:dodge] && @dodge_at<=time
        @windups.clear
        @post=nil
        dash(hero,dx,dy)
        dash(pet,u==0 && v==0 ? dx : u,u==0 && v==0 ? dy : v)
        sound("Quick Attack")
        @dodge_at=time+(scarf? ? (campaign? ? 1.2 : 1.25) : 1.75)
      end
      old_pet=[pet.x,pet.y] if pet.id=='pawmo'
      advance_trainer(dt,dx,dy,k[:run])
      update_bystanders(dt)
      charging=!@windups.empty? && !@windups.first[:landed]
      @post=nil if @post && hero.at(*@post)>6.75
      if pet.distance(hero)>8.5
        @windups.clear
        pet.clear_motion
        together
        emit(:switch,pet.x,pet.y,0.5,color:0x76edff)
      elsif charging || (pet.courtesy_until && time<pet.courtesy_until && time>=manual && !@post && !@greeting)
        # Plant the caster until contact so the attack really leaves the shown position.
        pet.walk=0
      elsif @greeting
        greeting_step(dt)
      else
        if time<@manual
          move(pet,u,v,5.7*dt*speed(pet)) if pet.distance(hero)<5.7 ||
            Math.hypot(pet.x+u*dt-hero.x,pet.y+v*dt-hero.y)<pet.distance(hero)
        end
        if @post
          follow_order(dt)
        elsif time>=@manual || pet.distance(hero)>6
          gap=pet.distance(hero)
          stride=[5.6+gap,9.5].min*dt*speed(pet)
          if k[:follow_gap]
            follow_at_distance(gap,k[:follow_gap],stride)
          elsif city? && !battle?
            steer_to(pet,hero.x,hero.y,[stride,gap-1.5].min,1.501)
          else
            steer_to(pet,hero.x,hero.y,stride,1.04)
          end
          together if !k[:follow_gap] && gap<0.25 && hero.walk==0
        end
      end
      travel=pet.at(*old_pet) if old_pet
      record_walk(travel) if travel && travel<=dt*12 && !k[:dodge] && hero.walk>0
      discover
      interact if k[:use]
      # Thrown items and partner actions do not take each other's cooldowns.
      heal if k[:heal]
      capture if k[:throw]
      enemy_ai(dt)
      @focus=target
      form_tick(k[:transform])
      deliver_moves
      [2,1,0].each do |slot|
        next unless k[slot] || (slot==0 && auto && focus && focus.aggro && pet.distance(focus)<=RANGE[0])
        break if skill(slot)
      end
      pulse
      if hero.hp<=0 || pet.hp<=0
        rescue_party
      end
      camera(dt)
    end

    def rescue_party
      land(0)
      say("营地救援队把你们送回来了。体力已恢复，收集进度保留。",4.2)
    end
    def advance_trainer(dt,dx,dy,run)
      # A short weight shift when changing direction also rounds diagonal
      # corners. Collision and input still run on every simulation tick.
      length=Math.hypot(dx,dy)
      target=length>0 ? (run ? 6.8 : 4.5)*speed(hero)/length : 0.0
      ease=1-Math.exp(-dt*(length>0 ? 19 : 33))
      @velocity_x=(@velocity_x||0.0)*(1-ease)+dx*target*ease
      @velocity_y=(@velocity_y||0.0)*(1-ease)+dy*target*ease
      pace=Math.hypot(@velocity_x,@velocity_y)
      if pace<0.10 || (length==0 && (@greeting || hero.animating?(time)))
        @velocity_x=@velocity_y=0.0
        hero.walk=0
      else
        move(hero,@velocity_x,@velocity_y,pace*dt)
      end
    end

    def move(a,dx,dy,amount)
      size=Math.hypot(dx,dy)
      if size<0.001 || amount<=0
        a.walk=0
        return 0
      end
      x,y=a.x,a.y
      others=nearby_bodies(a,amount)
      # Small collision steps for fast dodge rolls and slower macOS frames.
      steps=[1,(amount/0.22).ceil].max
      sx,sy=dx*amount/size/steps,dy*amount/size/steps
      steps.times do
        u,v=floor_step(a,sx,sy)
        if others.empty?
          a.x+=u;a.y+=v
        else
          hit=contact_step(a,u,v,others)
          if hit && (a.equal?(hero) || a.equal?(pet)) && amount<0.8 && yielding?(hit)
            make_room(hit,a,sx,sy,Math.hypot(sx,sy))
          end
        end
      end
      length=a.at(x,y)
      dx,dy=a.x-x,a.y-y if length>0.0001
      a.face(dx,dy)
      a.footprint!(length,time,@tick_seconds||1.0/60)
      a.walk=length>0 ? a.walk+length : 0
      length
    end

    def steer_to(a,tx,ty,amount,stop)
      return a.walk=0 if a.at(tx,ty)<=stop
      dist=a.at(tx,ty)
      tx+=(a.x-tx)*stop/dist;ty+=(a.y-ty)*stop/dist
      routed_step(a,tx,ty,[amount,dist-stop].min)
    end

    def clear_walk?(x,y,u,v)
      world.walk_segment?(x,y,u,v)
    end

    def follow_at_distance(gap,spacing,stride)
      if gap>=spacing-0.18
        return steer_to(pet,hero.x,hero.y,[stride,gap-spacing].min,spacing+0.02)
      end
      # Make room on our current side of the trainer. If a wall cuts this
      # step short, slide along it. A doorway needn't fit the full spacing.
      hx,hy=hero.forward
      ux,uy=gap>0.05 ? [(pet.x-hero.x)/gap,(pet.y-hero.y)/gap] : [-hx,-hy]
      step=[stride,spacing-gap].min
      directions=[[ux,uy],[-hx,-hy],[-hy,hx],[hy,-hx],[hx,hy]]
      clear=directions.select do |dx,dy|
        dx*ux+dy*uy>=-0.001 && world.walk?(pet.x+dx*step,pet.y+dy*step)
      end
      return pet.walk=0 if clear.empty?
      dx,dy=clear.max_by { |u,v| u*ux+v*uy-0.06*(u*hx+v*hy) }
      pet.path=nil
      move(pet,dx,dy,step)
    end

    def dash(a,dx,dy)
      dx,dy=a.forward if dx==0 && dy==0
      emit(:dash,a.x,a.y,0.33,dx:dx,dy:dy)
      a.immune=time+0.43
      a.stun=-1
      x,y=a.x,a.y
      move(a,dx,dy,1.95)
      a.dash_vector=[a.x-x,a.y-y,time]
      a.pose!(:dodge,time,0.32)
    end

    def camera(dt)
      fight=battle?
      hero_x=(hero.x+pet.x)/2
      hero_y=(hero.y+pet.y)/2
      if fight && focus
        hero_x+=((focus.x-hero_x)*0.24).clamp(-1.0,1.0)
        hero_y+=((focus.y-hero_y)*0.16).clamp(-0.65,0.65)
      end
      # Give split controls a little extra room if the partner is near the tether.
      scale=fight ? 1.38-[(pet.y-hero.y).abs-3,0].max*0.055 : (@greeting ? 1.22 : 1.0)
      @zoom+=(scale-zoom)*(1-Math.exp(-dt*5.4))
      @view_x+=(hero_x-view_x)*(1-Math.exp(-dt*10))
      @view_y+=(hero_y-view_y)*(1-Math.exp(-dt*10))
    end
  end
end

require_relative 'contacts'
