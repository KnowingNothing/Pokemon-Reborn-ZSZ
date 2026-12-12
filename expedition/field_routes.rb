module Azure
  class Game
    def path_clear?(a,x,y,u,v,crowd)
      first_contact(a,u-x,v-y,crowd,x,y)[1].nil? && world.walk_segment?(x,y,u,v)
    end

    def approach_spot(a,xy,crowd)
      x,y=xy
      return xy if contact_free?(a,x,y,crowd)
      # Stop on the approachable side if the player clicks an occupied spot.
      dirs=Contacts::DIRECTIONS.sort_by { |u,v| -(u*(a.x-x)+v*(a.y-y)) }
      1.upto(12) do |ring|
        dirs.each do |u,v|
          px=x+u*ring*0.23;py=y+v*ring*0.23*Contacts::DEPTH
          return [px,py] if contact_free?(a,px,py,crowd) && world.walk_segment?(x,y,px,py)
        end
      end
      nil
    end

    def route_anchors(a,x,y,crowd,pitch)
      nodes=[]
      (-2..2).each do |i|
        (-2..2).each do |j|
          u=((x/pitch).round+i)*pitch;v=((y/pitch).round+j)*pitch
          next if Math.hypot(x-u,y-v)>2.3 || !world.walk?(u,v)
          nodes<<[u,v] if path_clear?(a,x,y,u,v,crowd)
        end
      end
      nodes
    end

    def floor_route(a,goal,crowd,leash=nil,pitch=1,range=nil)
      dest=approach_spot(a,goal,crowd)
      return unless dest
      return [dest] if path_clear?(a,a.x,a.y,*dest,crowd)
      tx,ty=dest; ends=route_anchors(a,tx,ty,crowd,pitch)
      return if ends.empty?
      cost={}; prev={}; front=[]
      route_anchors(a,a.x,a.y,crowd,pitch).each do |cell|
        u,v=cell
        cost[cell]=a.at(u,v)
        prev[cell]=nil
        front<<[cost[cell]+Math.hypot(tx-u,ty-v),cell]
      end
      found=nil
      until front.empty? || prev.size>4800
        i=front.each_index.min_by { |j| front[j][0] }
        _,cell=front.delete_at(i)
        if ends.include?(cell)
          found=cell;break
        end
        x,y=cell
        [[1,0],[0,1],[-1,0],[0,-1]].each do |dx,dy|
          u=x+dx*pitch;v=y+dy*pitch;node=[u,v]
          next if cost.key?(node) || (leash && hero.at(u,v)>leash) || (range && a.at(u,v)>range)
          next unless world.walk?(u,v) && (pitch!=1 || world.passable_edge?(x,y,u,v)) && path_clear?(a,x,y,u,v,crowd)
          cost[node]=cost[cell]+pitch;prev[node]=cell
          front<<[cost[node]+Math.hypot(tx-u,ty-v),node]
        end
      end
      return unless found
      path=[dest]
      while found
        path<<found unless path.last==found
        found=prev[found]
      end
      path.reverse
    end

    def walking_crowd(a)
      (mobile_bodies+field_cast.values).reject { |b| b.equal?(a) }
    end
    def route_for(a,goal,leash=nil,range:nil)
      crowd=walking_crowd(a)
      # A companion or a pedestrian can make room where a passage only fits
      # one traveller. Solid contact still applies to each actual footstep.
      fixed=crowd.reject { |b| yielding?(b) }
      crowd.reject! { |b| yielding?(b) && !contact_free?(a,*goal,[b]) }
      path=floor_route(a,goal,crowd,leash,1,range) || floor_route(a,goal,crowd,leash,0.5,range)
      return path if path || fixed==crowd
      floor_route(a,goal,fixed,leash,1,range) || floor_route(a,goal,fixed,leash,0.5,range)
    end
    def simplify_route(a,path)
      crowd=walking_crowd(a)
      x,y=a.x,a.y;out=[]
      until path.empty?
        n=[path.length-1,12].min
        n-=1 while n>0 && !path_clear?(a,x,y,*path[n],crowd)
        x,y=path[n];out<<[x,y]
        path.shift(n+1)
      end
      out
    end
    def guide_route(goal,count)
      stamp=[world,goal,hero.x.round,hero.y.round,cast_revision,(time*2).floor]
      if @guide_stamp!=stamp
        @guide_stamp=stamp
        x,y=hero.x,hero.y
        @guide_steps=[]
        base=world.trail(hero,goal,400)
        crowd=walking_crowd(hero).reject { |b| yielding?(b) }
        u,v=x,y
        clear=!base.empty? && base.all? do |px,py|
          ok=path_clear?(hero,u,v,px,py,crowd)
          u,v=px,py;ok
        end
        route=clear ? base : (route_for(hero,goal) || base)
        route.each do |u,v|
          steps=[1,Math.hypot(u-x,v-y).ceil].max
          1.upto(steps) { |i| f=i.to_f/steps;@guide_steps<<[x+(u-x)*f,y+(v-y)*f] }
          x,y=u,v
        end
      end
      @guide_steps.take(count)
    end
  end
end
