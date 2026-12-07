module Azure
  # Simulation time also drives animation contact frames. A menu freezes both.
  module Motion
    COUNTS={idle:6,walk:8,run:8,strike:7,beam:7,burst:7,hurt:5,greet:7,
            toss:7,mend:7,dodge:6,command:6}.freeze
    MOVES=[:strike,:beam,:burst].freeze
    WINDUP=[0.14,0.26,0.36].freeze
    RECOVERY=[0.23,0.32,0.44].freeze
    Response=Struct.new(:clip,:at,:life,:dir,:from,:to)

    def pose!(clip,now,life,from=0.0,to=1.0)
      @motion=Response.new(clip,now,life,dir,from,to)
    end

    def animating?(now)
      @motion && now<@motion.at+@motion.life
    end

    def atlas_pose(now,idle_clock=now)
      if down
        return [:hurt,2,dir]
      end
      if cast
        g=cast
        t=((now-g[:start])/(g[:end]-g[:start])).clamp(0.0,1.0)
        return [MOVES.fetch(g[:slot]),(t*2.9).floor,dir]
      end
      if animating?(now)
        m=@motion
        f=m.from+(m.to-m.from)*((now-m.at)/m.life).clamp(0.0,1.0)
        return [m.clip,(f*(COUNTS.fetch(m.clip)-1)).round,m.dir]
      end
      if @stepped_at && now-@stepped_at<0.10
        tag=@running ? :run : :walk
        return [tag,((@stride||0)*8/(@running ? 3.03 : 2.5)).floor%8,dir]
      end
      [:idle,((idle_clock*4.7+x*0.28+y*0.15).floor%6),dir]
    end

    def footprint!(length,now,dt,running=nil)
      return if length<=0.0001
      @stride=(@stride||0)+length
      @stepped_at=now
      @running=running.nil? ? length/dt>5.35 : running
    end

    def clear_motion
      @motion=@stepped_at=@dash_vector=nil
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

    def greet_partner
      return false if battle? || !@windups.empty? || @greeting || (@greet_after && time<@greet_after)
      @post=nil; @manual=0
      @greeting={until:time+3.8}
      true
    end

    def greeting_step(dt)
      if time>=@greeting[:until]
        @greeting=nil
        return
      end
      dx,dy=pet.x-hero.x,pet.y-hero.y
      if @greeting[:contact]
        if !@greeting[:answered] && time>=@greeting[:contact]
          @greeting[:answered]=true
          @in_sync=pet.id
          emit(:bond,(hero.x+pet.x)/2,(hero.y+pet.y)/2,0.85,color:TYPES[pet.type][1])
          sound('Heal Bell')
          say("#{pet.name}回应了你。下一招起手更快。",2)
        end
      elsif pet.distance(hero)>1.14 || !world.sight?(hero.x,hero.y,pet)
        steer_to(pet,hero.x,hero.y,dt*5.4*speed(pet),1.01)
      else
        hero.face(dx,dy);pet.face(-dx,-dy)
        hero.pose!(:greet,time,1.12);pet.pose!(:greet,time,1.12)
        @greeting={contact:time+0.48,until:time+1.12}
        @greet_after=time+1.38
      end
    end

    def accept_move(slot)
      return false if cooldown(slot)>0 || pet.stun>time || @windups.size>=2
      @clocks[pet.id][slot]=time+CD.fetch(slot)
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
