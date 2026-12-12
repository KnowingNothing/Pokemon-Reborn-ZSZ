module Azure
  # Coordinates are ground contacts in map cells. Vertical foreshortening applies
  # to the floor ellipse only. Hair, flames, tails and wing tips may cross in view.
  module Contacts
    DEPTH=0.78
    RADII=JSON.parse(File.read(File.join(__dir__,'contact_radii.json'))).freeze
    DIRECTIONS=16.times.map { |i| a=i*Math::PI/8; [Math.cos(a),Math.sin(a)] }.freeze
  end

  class Actor
    attr_accessor :courtesy_until,:bypass_side,:contact_path,:contact_goal,:plan_after
    def contact_radius
      return 0.48 if side==:trainer || side==:resident
      base=Contacts::RADII.fetch(field_species,0.53)
      down ? base*0.68 : base
    end
  end

  class Bystander < Actor
    attr_reader :behaviour,:mark
    def initialize(id,x,y,human,behaviour)
      super(id,x,y,1,human ? :resident : :visitor)
      @behaviour=behaviour;@mark=[x,y]
    end
  end

  class Game
    def mobile_bodies
      [hero,pet,@escort,@ally].compact+near.select { |w| !w.down || (time<=w.down+12 && recruitable(w)) }
    end
    def cast_revision
      [world,@house]
    end
    def field_marks
      if @house
        x,y=world.host
        yield :resident,'resident',x,y-1.08,true,:host
      end
    end
    def interaction_spaces
      @house ? [world.entry,world.host,world.evidence] : []
    end
    # Off-camera residents occupy the same positions as those in view. New
    # cast members claim separate spots before either rendering or input.
    def field_cast
      key=cast_revision
      return @field_cast if @cast_key==key
      old=@cast_key && @cast_key[0].equal?(world) ? @field_cast : {}
      @cast_key=key;@field_cast={}
      taken=mobile_bodies
      # Leave room for a visitor to stand at a switch, door or conversation.
      reserved=interaction_spaces.uniq.map { |x,y| Actor.new('visitor',x,y,1,:trainer) }
      @reserved_floor=reserved
      field_marks do |tag,id,x,y,human,behaviour|
        next if @field_cast.key?(tag)
        space=[:water,:altar].include?(behaviour) || tag==:moon_voice ? taken : taken+reserved
        a=old[tag]
        unless a && a.id==id && a.behaviour==behaviour && a.mark==[x,y] && contact_free?(a,a.x,a.y,space)
          a=Bystander.new(id,x,y,human,behaviour)
          ground=![:water,:altar].include?(behaviour)
          origin=ground ? world.nearest(x,y) : [x,y]
          next unless origin
          spot=open_contact_spot(a,*origin,space,ground,staging:true) || open_contact_spot(a,*origin,taken,ground)
          next unless spot
          a.x,a.y=spot
          a.home=spot
        end
        @field_cast[tag]=a;taken<<a
      end
      @field_cast
    end
    def settle_contacts
      cast=field_cast.values
      # Old saves and scripted transfers can land a trainer inside a resident.
      # The transition chooses clear floor before controls resume.
      place_clear(hero,hero.x,hero.y,cast) unless contact_free?(hero,hero.x,hero.y,cast)
      taken=[hero]+cast
      mobile_bodies.drop(1).each do |a|
        place_clear(a,a.x,a.y,taken) unless contact_free?(a,a.x,a.y,taken)
        taken<<a
      end
    end
    def place_clear(a,x,y,others=nearby_bodies(a,6))
      spot=open_contact_spot(a,x,y,others)
      if spot
        a.x,a.y=spot
        a.contact_path=nil
      end
      !!spot
    end
    def nearby_bodies(a,reach)
      r=a.contact_radius+reach
      bodies=mobile_bodies+field_cast.values
      bodies+=@reserved_floor if a.is_a?(Bystander) && @reserved_floor
      bodies.select do |b|
        next false if a.equal?(b)
        size=r+b.contact_radius
        (a.x-b.x).abs<=size && (a.y-b.y).abs<=size*Contacts::DEPTH+reach
      end
    end
    def contact_free?(a,x,y,others)
      radius=a.contact_radius
      others.none? do |b|
        next false if a.equal?(b)
        gap=radius+b.contact_radius
        dx=x-b.x;dy=(y-b.y)/Contacts::DEPTH
        dx*dx+dy*dy<gap*gap-0.000001
      end
    end
    def open_contact_spot(a,x,y,others,ground=true,staging:false)
      return [x,y] if (!ground || world.walk?(x,y)) && contact_free?(a,x,y,others)
      1.upto(14) do |ring|
        Contacts::DIRECTIONS.each do |dx,dy|
          u=x+dx*ring*0.30;v=y+dy*ring*0.30*Contacts::DEPTH
          next unless (!ground || (world.walk?(u,v) && (staging || world.walk_segment?(x,y,u,v)))) && contact_free?(a,u,v,others)
          return [u,v]
        end
      end
      nil
    end
    # First intersection along the entire step in the ground plane; a fast
    # dodge cannot hop over a small body. Existing contacts may move apart.
    def first_contact(a,dx,dy,others,x=a.x,y=a.y)
      uy=dy/Contacts::DEPTH
      length2=dx*dx+uy*uy
      fraction=1.0; hit=nil
      return [fraction,hit] if length2<1e-12
      radius=a.contact_radius
      others.each do |b|
        px=x-b.x;py=(y-b.y)/Contacts::DEPTH
        dot=px*dx+py*uy
        next if dot>=0
        gap=radius+b.contact_radius
        c=px*px+py*py-gap*gap
        disc=dot*dot-length2*c
        next if disc<=0
        t=c<=0 ? 0.0 : c/(-dot+Math.sqrt(disc))
        next unless t<fraction
        fraction=t;hit=b
      end
      [fraction,hit]
    end
    def floor_step(a,dx,dy)
      return [dx,dy] if world.walk_segment?(a.x,a.y,a.x+dx,a.y+dy)
      dx=0.0 unless world.walk_segment?(a.x,a.y,a.x+dx,a.y)
      dy=0.0 unless world.walk_segment?(a.x+dx,a.y,a.x+dx,a.y+dy)
      [dx,dy]
    end
    def contact_step(a,dx,dy,others)
      fraction,b=first_contact(a,dx,dy,others)
      a.x+=dx*fraction;a.y+=dy*fraction
      return unless b
      nx=a.x-b.x;ny=(a.y-b.y)/Contacts::DEPTH
      d=Math.hypot(nx,ny)
      return b if d<0.00001
      nx/=d;ny/=d
      inward=dx*nx+dy/Contacts::DEPTH*ny
      tx=(dx-inward*nx)*(1-fraction);ty=(dy-inward*ny*Contacts::DEPTH)*(1-fraction)
      tx,ty=floor_step(a,tx,ty)
      slide,_=first_contact(a,tx,ty,others)
      a.x+=tx*slide;a.y+=ty*slide
      b
    end
    # Navigation may change its mind about the path. Each actor still has
    # to cover the distance on foot through the same swept movement routine.
    def routed_step(a,tx,ty,amount)
      return 0 if amount<=0
      if a.contact_goal && Math.hypot(tx-a.contact_goal[0],ty-a.contact_goal[1])>0.95
        a.contact_path=a.plan_after=nil
      end
      unless a.contact_path || (a.plan_after && time<a.plan_after)
        d=a.at(tx,ty)
        f=[1.0,0.82/[d,0.001].max].min
        unless path_clear?(a,a.x,a.y,a.x+(tx-a.x)*f,a.y+(ty-a.y)*f,nearby_bodies(a,1.0))
          goal=world.nearest(tx,ty)
          route=route_for(a,goal,a.equal?(pet) && post ? 7 : nil,range:[d+3.5,13].min) if goal
          if route
            a.contact_path=simplify_route(a,route)
            a.contact_path.shift while a.contact_path.first && a.at(*a.contact_path.first)<0.035
            a.contact_path=nil if a.contact_path.empty?
          end
          a.contact_goal=[tx,ty];a.plan_after=time+0.32
        end
      end
      x,y=a.contact_path ? a.contact_path.first : [tx,ty]
      step=[amount,a.at(x,y)].min
      d=move(a,x-a.x,y-a.y,step)
      if a.contact_path
        a.contact_path.shift if a.at(x,y)<0.035
        a.contact_path=nil if a.contact_path.empty? || d<step*0.2
      end
      d
    end
    def yielding?(b)
      return !@post && time>=manual && @windups.empty? && !@greeting if b.equal?(pet)
      return true if b.equal?(@escort)
      b.is_a?(Bystander) && [:stand,:patrol].include?(b.behaviour) &&
        (b.side==:resident || b.contact_radius<=1.05)
    end
    def make_room(b,walker,dx,dy,stride)
      return false if dx==0 && dy==0
      n=Math.hypot(dx,dy);dx/=n;dy/=n
      # Try the open shoulder first. In single file the companion can take
      # one step forward; it never trades places with the player.
      side=(b.x-walker.x)*(-dy)+(b.y-walker.y)*dx
      sign=b.bypass_side || (side<0 ? -1 : 1)
      crowd=nearby_bodies(b,stride)
      directions=Contacts::DIRECTIONS.sort_by do |u,v|
        lateral=(-dy*u+dx*v)*sign
        forward=dx*u+dy*v
        # Either shoulder is better than backing up the corridor. At a bend,
        # allow an oblique step along the wall until there is space to pass.
        -(lateral.abs+0.12*lateral+0.28*forward)
      end
      physical=crowd.reject { |a| @reserved_floor && @reserved_floor.include?(a) }
      [crowd,physical].uniq.each do |obstacles|
        directions.each do |u,v|
          x=b.x+u*stride;y=b.y+v*stride
          next if b.is_a?(Bystander) && Math.hypot(x-b.home[0],y-b.home[1])>2.6
          next unless world.walk_segment?(b.x,b.y,x,y) && first_contact(b,u*stride,v*stride,obstacles)[0]>=0.99999
          b.x=x;b.y=y;b.face(u,v);b.footprint!(stride,time,@tick_seconds || 1.0/60)
          b.walk+=stride;b.courtesy_until=time+0.32
          b.bypass_side=u*(-dy)+v*dx<0 ? -1 : 1
          return true
        end
      end
      false
    end
    def update_bystanders(dt)
      field_cast.each_value do |a|
        next unless a.behaviour==:patrol || a.courtesy_until
        next if a.at(hero.x,hero.y)>24
        next if a.courtesy_until && time<=a.courtesy_until
        if a.courtesy_until
          next if a.at(hero.x,hero.y)<1.85 || a.at(pet.x,pet.y)<1.55
          a.courtesy_until=a.bypass_side=nil if a.at(*a.home)<0.08
        end
        x,y=a.home
        if a.behaviour==:patrol && !a.courtesy_until
          if a.at(hero.x,hero.y)<2.4
            a.walk=0;next
          end
          x+=Math.sin(time+x*9.6+y)*0.85
        end
        d=a.at(x,y)
        move(a,x-a.x,y-a.y,[d,dt*1.8].min) if d>0.035
      end
    end
    # The same rule limits animated foot travel. Sharing half the free
    # distance lets two simultaneous windups lean toward one another safely.
    def pose_travel(a,dx,dy)
      first_contact(a,2*dx,2*dy,nearby_bodies(a,2*Math.hypot(dx,dy)))[0]
    end
  end
end

require_relative 'field_routes'
