module Azure
  # The eyes move first. Neck and shoulders catch up while locomotion and
  # combat keep their own facing. Times are in seconds at any display rate.
  class Attention
    Target=Struct.new(:key,:x,:y,:height,:priority,:radius,:fleeting,:audible)
    attr_reader :key,:eyes_x,:eyes_y,:head_x,:head_y,:blink,:since,:last_seen

    def initialize(seed)
      @observer=seed
      @seed=seed.to_s.bytes.reduce(17) { |s,c| (s*31+c)%65521 }
      @eyes_x=@eyes_y=@head_x=@head_y=@blink=0.0
      @known={}; @next_scan=-1.0; @since=-1.0
    end

    FORWARD=[[0,1],[-1,0],[1,0],[0,-1]].freeze
    def choose(now,x,y,dir,targets,world)
      present={}; best=nil; highest=-Float::INFINITY
      vx,vy=FORWARD.fetch(dir)
      targets.each do |t|
        next if t.key==@observer
        dx=t.x-x; dy=t.y-y; distance=Math.hypot(dx,dy)
        next if distance>t.radius || distance<0.15
        next if t.fleeting && distance>1.4 && (vx*dx+vy*dy)<-0.65*distance
        # Inspect the near edge of solid landmarks, while walls between the
        # observer and that edge still occlude the target.
        ray=[distance-(t.fleeting ? 0.72 : 0.24),0].max
        next if !t.audible && world.reach(x,y,dx/distance,dy/distance,ray)+0.001<ray
        present[t.key]=now
        if t.fleeting && @known[t.key] && now-@known[t.key][0]>1.65
          next
        end
        score=t.priority-distance*0.32
        score+=now-@since<0.48 ? 2.6 : 0.7 if t.key==@key
        if score>highest
          best=t; highest=score
        end
      end
      @known.delete_if { |_,v| now-v[1]>1.6 }
      present.each { |k,t| @known[k][1]=t if @known[k] }
      @known[best.key] ||= [now,now] if best && best.fleeting
      if best&.key!=@key
        @since=now
        @key=best&.key
      end
      @target=best
    end

    def tick(now,signature,x,y,eye_height,dir,targets,world)
      if now>=@next_scan || signature!=@signature
        choose(now,x,y,dir,targets,world)
        @signature=signature; @next_scan=now+0.085
      end
      tx=ty=0.0
      if @target
        # Replace the sampled position when a moving target crosses the actor.
        t=targets.find { |v| v.key==@key } || @target
        dx=t.x-x; dy=t.y-y; distance=Math.hypot(dx,dy)
        tx=(dx/[distance*0.76,0.42].max).clamp(-1.0,1.0)
        ty=(Math.atan2(eye_height-t.height,[distance*0.74,0.42].max)*1.34+
            0.20*dy/[distance,0.4].max).clamp(-1.0,1.0)
      end
      aim(now,tx,ty)
    end

    def aim(now,tx,ty)
      dt=@last_seen ? (now-@last_seen).clamp(0.0,0.12) : 1.0/60
      @last_seen=now
      eyes=1-Math.exp(-dt*22)
      @eyes_x+=(tx-@eyes_x)*eyes; @eyes_y+=(ty-@eyes_y)*eyes
      # Neck rotation begins after the saccade and settles through the neck.
      neck=1-Math.exp(-dt*(now-@since<0.09 ? 1.4 : 6.8))
      @head_x+=(@eyes_x-@head_x)*neck; @head_y+=(@eyes_y-@head_y)*neck
      @blink_at ||= now+1.7+(@seed%271)*0.009
      elapsed=now-@blink_at
      @blink=if elapsed.between?(0.0,0.16)
        elapsed<0.065 ? elapsed/0.065 : (0.16-elapsed)/0.095
      else
        0.0
      end
      if elapsed>0.16
        @seed=(25173*@seed+13849)%65521
        @blink_at=now+2.25+(@seed%275)*0.01
      end
      self
    end
  end
end
