require "json"

module Azure
  class World
    attr_reader :width, :height, :places, :props, :nests, :scarf, :maze
    def initialize(path)
      grid = JSON.parse(File.binread(path))
      @packed_surfaces=grid['surfaces']
      @places, @props, @nests, @solid, @tiles, @zones =
        grid.values_at(*%w[places props nests solid tiles zones])
      @height, @width = @tiles.size, @tiles.first.size
      @maze,@scarf=grid.fetch("maze"),grid.fetch("scarf")
      index_island_scenery unless @zones.empty?
      @chunks = {}
      @props.each do |prop|
        x,y = prop
        (@chunks[x/16 + (y/16)*32] ||= []) << prop
      end
    end

    def each_prop(x,y,d)
      ((y-d).floor/16..(y+d).ceil/16).each do |j|
        ((x-d).floor/16..(x+d).ceil/16).each do |i|
          arr = @chunks[i+j*32]
          arr.each { |p| yield p if (p[0]-x).abs<=d && (p[1]-y).abs<=d } if arr
        end
      end
    end
    def open?(x,y)
      x>=0 && y>=0 && x<@width && y<@height && @solid[y].getbyte(x)==48
    end
    # Half-width and depth of each painted base, measured in map cells. A
    # trunk, a signpost and a whole roof do not occupy the same square.
    PROP_BASES=[
      [0.29,0.20],[0.26,0.18],[0.28,0.19],[0.29,0.20],
      [0.61,0.31],[0.43,0.24],[0.62,0.35],[0.37,0.25],
      [1.67,0.58],[1.36,0.73],[0.81,0.44],[1.64,0.51],
      [1.19,0.54],[0.18,0.15],[0.48,0.22],[0.66,0.36]
    ].freeze
    def index_island_scenery
      @prop_bases={}
      @props.each do |x,y,kind|
        rx,ry=PROP_BASES.fetch(kind)
        factor=kind<5 ? 0.83+((x*13+y*17)%29)*0.011 : 1.0
        rx*=factor; ry*=factor
        cy=y+0.32-ry
        box=[x,cy,rx,ry,[8,11,12,14].include?(kind)]
        ((cy-ry-0.18).round..(cy+ry+0.18).round).each do |j|
          ((x-rx-0.20).round..(x+rx+0.20).round).each do |i|
            (@prop_bases[j*@width+i]||=[])<<box
          end
        end
      end
      @prop_bases.each_key do |key|
        x=key%@width;y=key/@width
        @solid[y].setbyte(x,49) if scenery_hit?(x,y,0.20,0.18)
      end
    end
    def scenery_hit?(x,y,mx,my)
      objects=@prop_bases[y.round*@width+x.round]
      objects && objects.any? do |cx,cy,rx,ry,square|
        u=(x-cx).abs/(rx+mx); v=(y-cy).abs/(ry+my)
        square ? u<=1 && v<=1 : u*u+v*v<=1
      end
    end
    def island_floor?(x,y)
      return false if x<0 || y<0 || x>=@width || y>=@height || @tiles[y].getbyte(x)==126
      # The contiguous walls of the flower maze also support its raised floor.
      !x.between?(@maze[0],@maze[2]) || !y.between?(@maze[1],@maze[3]) || open?(x,y)
    end
    def passable_edge?(x,y,u,v)
      # Map-specific room and street classes provide their own floor tests.
      !@prop_bases || walk_segment?(x,y,u,v)
    end
    def walk?(x,y)
      l,r,t,b=(x-0.20).round,(x+0.20).round,(y-0.18).round,(y+0.18).round
      island_floor?(l,t) && island_floor?(r,t) && island_floor?(l,b) && island_floor?(r,b) && !scenery_hit?(x,y,0.20,0.18)
    end
    def nearest(x,y)
      return [x,y] if walk?(x,y)
      (-4..4).flat_map { |dy| (-4..4).map { |dx| [x.round+dx,y.round+dy] } }
        .select { |a,b| walk?(a,b) }.min_by { |a,b| (a-x)**2+(b-y)**2 }
    end
    # How much floor surrounds this spot? Interpolate the neighbourhoods
    # so crossing a tile boundary never changes a creature's size in one frame.
    def floor_space(x,y)
      ix=x.floor; iy=y.floor; u=x-ix; v=y-iy
      top=tile_space(ix,iy)*(1-u)+tile_space(ix+1,iy)*u
      bottom=tile_space(ix,iy+1)*(1-u)+tile_space(ix+1,iy+1)*u
      top*(1-v)+bottom*v
    end

    def tile_space(x,y)
      return 0.0 unless x.between?(0,@width-1) && y.between?(0,@height-1)
      @floor_spaces ||= {}
      @floor_spaces[x+y*@width] ||= begin
        left=[x-3,0].max; length=[x+4,@width].min-left
        clear=([y-3,0].max..[y+3,@height-1].min).sum { |j| @solid[j].byteslice(left,length).count('0') }
        ((clear-10)/32.0).clamp(0.0,1.0)
      end
    end
    def zone(x,y)
      @zones[y.round].getbyte(x.round)-48
    end
    def wet?(x,y)
      x>=0 && y>=0 && x.round<@width && y.round<@height &&
        [119,126].include?(@tiles[y.round].getbyte(x.round))
    end

    def in_maze?(a)
      a.x.between?(maze[0],maze[2]) && a.y.between?(maze[1],maze[3])
    end

    # A ray can cross water but not a tree trunk, crystal, wall or building.
    def reach(x,y,dx,dy,length)
      steps=(length*5).ceil
      return length if steps==0
      unit=length.to_f/steps
      1.upto(steps) do |i|
        u=x+i*unit*dx; v=y+i*unit*dy
        if @prop_bases
          clear=(island_floor?(u.round,v.round) || wet?(u,v)) && !scenery_hit?(u,v,0,0)
        else
          clear=open?(u.round,v.round) || wet?(u,v)
        end
        return (i-1)*unit unless clear
      end
      length
    end
    def sight?(x,y,a)
      d=a.at(x,y)
      return true if d<0.3
      reach(x,y,(a.x-x)/d,(a.y-y)/d,d)>=d
    end

    # User-issued standing orders require a reachable square within the leash.
    # Including the root recentres the actor before turning a tight corner.
    def walk_segment?(x,y,u,v)
      steps=(Math.hypot(u-x,v-y)*10).ceil
      (1..steps).all? do |i|
        f=i.to_f/steps
        walk?(x+(u-x)*f,y+(v-y)*f)
      end
    end
    def nav_anchor(x,y)
      u=x.round;v=y.round
      return [u,v] if walk?(u,v) && walk_segment?(x,y,u,v)
      (-2..2).flat_map { |dx| (-2..2).map { |dy| [u+dx,v+dy] } }
        .sort_by { |a,b| (a-x)**2+(b-y)**2 }.find { |a,b| walk?(a,b) && walk_segment?(x,y,a,b) }
    end
    def route(pet,goal,hero)
      root=nav_anchor(pet.x,pet.y)
      return unless root
      queue=[root]
      prev={root=>nil}
      queue.each do |p|
        if p==goal
          path=[]
          while p
            path<<p
            p=prev[p]
          end
          return path.reverse
        end
        x,y=p
        [[x+1,y],[x-1,y],[x,y+1],[x,y-1]].each do |n|
          next if prev.key?(n) || hero.at(*n)>7 || !open?(*n) || !passable_edge?(x,y,*n)
          prev[n]=p
          queue<<n
        end
      end
      nil
    end

    # First waypoint of a short local path when pursuit around a grove stalls.
    def detour(x,y,tx,ty)
      root=[x.round,y.round]
      queue=[root]
      first={root=>root}
      best=root
      score=(root[0]-tx)**2+(root[1]-ty)**2
      queue.each do |point|
        break if first.size>190
        u,v=point
        [[u+1,v],[u,v+1],[u-1,v],[u,v-1]].each do |p|
          next if first.key?(p) || !open?(*p) || !passable_edge?(u,v,*p)
          first[p]=point==root ? p : first[point]
          queue << p
          d=(p[0]-tx)**2 + (p[1]-ty)**2
          if d<score
            best,score=p,d
            return first[best] if score<0.55
          end
        end
      end
      first[best]
    end
  end

  # Progress only. Active effects and wild battles are recreated on entry.
  # A damaged or unknown save is never silently replaced.
  class Save
    def initialize(folder,file="AzureIsland.json")
      @name=File.join(folder,file)
    end
    def read
      return nil unless File.exist?(@name)
      state=JSON.parse(File.binread(@name))
      raise '无法读取这个版本的探险存档' unless state['v']==1
      state
    end
    def write(data)
      temp=@name+".#{Process.pid}.tmp"
      begin
        File.open(temp,"wb") { |f| f.write(JSON.generate(data)); f.flush; f.fsync }
        File.rename(temp,@name)
      ensure
        File.delete(temp) if File.file?(temp)
      end
    end
  end
end
