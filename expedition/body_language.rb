module Azure
  # Simulation time freezes in menus. Each actor, including wild and guest
  # partners, owns the start and release of its own reaction.
  module BodyLanguage
    PULSES={joy:[0.14,0.31,0.83], alarm:[0.08,0.37,1.06], effort:[0.085,0.08,0.53]}.freeze

    def express(kind,now,hold=0.0)
      @reactions||={}
      old=@reactions[kind]
      release=now+[PULSES.fetch(kind)[1],hold].max
      if old && now<=old[1]
        old[1]=[old[1],release].max
      else
        initial=expression(kind,now)
        @reactions[kind]=[now,release,initial]
      end
    end

    def expression(kind,now)
      return 0.0 unless @reactions && (span=@reactions[kind]) && !down && hp>0
      rise,_,fade=PULSES.fetch(kind)
      level=span[2]+(1-span[2])*Motion.ease((now-span[0])/rise)
      level*(1-Motion.ease((now-span[1])/fade))
    end
    def clear_expression
      @reactions=nil
    end
  end
end
