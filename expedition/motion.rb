require 'json'
require_relative 'body_language'

module Azure
  # Simulation time also drives animation contact frames. A menu freezes both.
  module Motion
    COUNTS=JSON.parse(File.read(File.join(__dir__,'motion_frames.json')),symbolize_names:true).freeze
    MOVES=[:strike,:beam,:burst].freeze
    REACH=[0.0,-0.07,-0.16,0.36,0.28,0.09,0.0].freeze
    GREET_SECONDS=1.12
    GREET_TOUCH=0.48
    REACH_POSE=0.60
    OPPOSITE=[3,2,1,0].freeze
    WINDUP=[0.14,0.26,0.36].freeze
    RECOVERY=[0.23,0.32,0.44].freeze
    Response=Struct.new(:clip,:at,:life,:dir,:from,:to)

    def pose!(clip,now,life,from=0.0,to=1.0)
      express(:effort,now,life) if MOVES.include?(clip)
      @motion=Response.new(clip,now,life,dir,from,to)
    end

    def animating?(now)
      @motion && now<@motion.at+@motion.life
    end

    def self.ease(t)
      t=t.clamp(0.0,1.0)
      t*t*(3-2*t)
    end

    # The painted hand reaches its farthest key at 60% of the sheet. Slow
    # into that pose precisely when the simulation awards partner contact.
    def self.greeting_phase(t)
      contact=GREET_TOUCH/GREET_SECONDS
      return REACH_POSE*ease(t/contact) if t<contact
      REACH_POSE+(1-REACH_POSE)*ease((t-contact)/(1-contact))
    end

    def self.sample(clip,phase,dir,looping=false)
      n=COUNTS.fetch(clip)
      frame=looping ? (phase*n).floor%n : (phase*(n-1)).round.clamp(0,n-1)
      [clip,frame,dir,phase]
    end

    def atlas_pose(now,idle_clock=now)
      return Motion.sample(:hurt,0.50,dir) if down
      if cast
        t=((now-cast[:start])/(cast[:end]-cast[:start])).clamp(0.0,1.0)
        return Motion.sample(MOVES.fetch(cast[:slot]),t*0.50,dir)
      end
      if animating?(now)
        m=@motion
        f=m.from+(m.to-m.from)*((now-m.at)/m.life).clamp(0.0,1.0)
        f=Motion.greeting_phase(f) if m.clip==:greet
        return Motion.sample(m.clip,f,m.dir)
      end
      if @stepped_at && (age=now-@stepped_at)<0.14
        phase=@stride_phase
        # Finish transferring weight onto the supporting foot when released.
        if age>0.035
          t=((age-0.035)/0.105).clamp(0.0,1.0)
          phase+=((phase*2).round*0.5-phase)*t*t*(3-2*t)
        end
        facing=@pivot_until && now<@pivot_until ? @pivot_side : dir
        return Motion.sample(@running ? :run : :walk,phase%1.0,facing,true)
      end
      Motion.sample(:idle,(idle_clock*0.67+x*0.045+y*0.027)%1.0,dir,true)
    end

    def stride_energy(now)
      return 0.0 unless @stepped_at
      (1-Motion.ease((now-@stepped_at)/0.24))*(@running ? 1.0 : 0.48)
    end

    def footprint!(length,now,dt,running=nil)
      return if length<=0.0001
      if !@stepped_at || now-@stepped_at>=0.16
        @stride_phase=0.0
        @gait_dir=@pivot_until=nil
      end
      if @gait_dir!=dir
        # A half-turn passes through a quarter view for five display ticks.
        # Combat and collision continue to use the actor's true facing.
        @pivot_until=@gait_dir==OPPOSITE.fetch(dir) ? now+0.085 : nil
        if dir==1 || dir==2
          @pivot_side=@last_vertical || 0
          @last_horizontal=dir
        else
          @pivot_side=@last_horizontal || 2
          @last_vertical=dir
        end
        @gait_dir=dir
      end
      # Walk and run share a phase. A speed change cannot swap the planted leg.
      @running=running.nil? ? length/dt>(@running ? 5.05 : 5.65) : running
      @stride_phase=(@stride_phase+length/(@running ? 3.03 : 2.5))%1.0
      @stepped_at=now
    end

    def clear_motion
      @motion=@stepped_at=@dash_vector=nil
      @gait_dir=@pivot_until=@last_horizontal=@last_vertical=nil
    end

    attr_accessor :dash_vector
    attr_reader :motion
  end

  class Game
    attr_reader :greeting,:in_sync,:windups

    def clear_actions
      @windups=[]
      @greeting=@in_sync=nil
      hero.clear_motion
      pet.clear_motion
    end

    def greet_partner(spacing=nil)
      return false if battle? || !@windups.empty? || @greeting || (@greet_after && time<@greet_after)
      @post=nil; @manual=0
      @greeting={until:time+3.8}
      if spacing.is_a?(Numeric)
        side=pet.x>=hero.x ? 1 : -1
        # Keep both faces readable. Where a wall blocks a side view, use an
        # open diagonal. The older close-range approach also works in alcoves.
        [[side,0],[-side,0],[side*0.8,0.6],[-side*0.8,0.6]].each do |dx,dy|
          x=hero.x+spacing*dx; y=hero.y+spacing*dy
          next unless clear_walk?(hero.x,hero.y,x,y) && contact_free?(pet,x,y,nearby_bodies(pet,spacing+2))
          @greeting[:place]=[x,y]
          break
        end
      end
      true
    end

    def greeting_step(dt)
      if time>=@greeting[:until]
        @greeting=nil
        return
      end
      dx,dy=pet.x-hero.x,pet.y-hero.y
      touch=[1.01,hero.contact_radius+pet.contact_radius+0.025].max
      if @greeting[:contact]
        if !@greeting[:answered] && time>=@greeting[:contact]
          @greeting[:answered]=true
          pet.express(:joy,time)
          p=train(pet.id);p['bond']=[p.fetch('bond',0)+1,99].min; @saving=true
          @in_sync=pet.id
          emit(:bond,(hero.x+pet.x)/2,(hero.y+pet.y)/2,0.85,color:TYPES[pet.type][1])
          sound('Heal Bell')
          hint=campaign? && {wreck:'它把耳朵贴在铁轨上，望向东边。',breaker:'它看了看青板，又望向你脚边的金板。',depot:'右边的磁带机还有一点嗡鸣。'}[step]
          say(hint || "#{pet.name}回应了你。下一招起手更快。",2.5)
        end
      elsif @greeting[:place] && pet.at(*@greeting[:place])>0.15
        steer_to(pet,*@greeting[:place],dt*5.4*speed(pet),0.09)
      elsif (!@greeting[:place] && pet.distance(hero)>touch+0.13) || !world.sight?(hero.x,hero.y,pet)
        steer_to(pet,hero.x,hero.y,dt*5.4*speed(pet),touch)
      else
        hero.face(dx,dy);pet.face(-dx,-dy)
        hero.pose!(:greet,time,Motion::GREET_SECONDS);pet.pose!(:greet,time,Motion::GREET_SECONDS)
        @greeting={contact:time+Motion::GREET_TOUCH,until:time+Motion::GREET_SECONDS}
        @greet_after=time+1.38
      end
    end

    def accept_move(slot)
      return false if cooldown(slot)>0 || pet.stun>time || @windups.size>=2
      @clocks[pet.id][slot]=time+move_cd(pet.id,slot)
      @windups<<{slot:slot,id:pet.id,target:focus}
      start_move(@windups.first) if @windups.length==1
      true
    end

    def start_move(entry)
      slot=entry[:slot]
      target=entry[:target]
      g=entry[:shape]=shape(pet,target && !target.down ? target : nil,slot)
      pet.face(g[:ux],g[:uy])
      sync=@in_sync==pet.id
      @in_sync=nil
      wait=Motion::WINDUP.fetch(slot)*(sync ? 0.55 : 1.0)
      entry[:at]=time+wait
      @greeting=nil
      pet.pose!(Motion::MOVES.fetch(slot),time,wait,0.0,0.50)
      unless hero.animating?(time)
        hero.face(g[:x]-hero.x,g[:y]-hero.y)
        hero.pose!(:command,time,0.43)
      end
      emit(:charge,pet.x,pet.y,wait,area:g,source:pet,color:TYPES[pet.type][1])
    end

    def deliver_moves
      return if @windups.empty?
      if pet.stun>time || pet.hp<=0 || pet.id!=@windups.first[:id]
        @windups.clear
        return
      end
      move=@windups.first
      return if time<move[:at]
      if move[:landed]
        @windups.shift
        start_move(@windups.first) unless @windups.empty?
      else
        resolve(pet,move[:shape].merge(fixture:move[:fixture],cue:move[:cue]))
        move[:landed]=true
        move[:at]=time+Motion::RECOVERY.fetch(move[:slot])
      end
    end
  end
end
