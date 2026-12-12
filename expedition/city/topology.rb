# Each painting has its own hand-traced floor. The simulation uses a single
# packed grid (for movement & collision); only paired doorways connect rooms.
# World-map coordinates are separate and follow the geography of the bay.
require 'json'
require_relative 'surfaces'
require_relative 'properties'
require_relative 'scenery'
module Azure
  module City
    DISTRICTS=%w[下橄榄石区 蛋白石区 橄榄石区 黑曜石公园 珊瑚港 缟玛瑙区 青金石区 南黑曜石区 地下铁路网 玛珂斯森林 潮汐岛 电系道馆 联盟大厅 苔水工厂 训练家学校 静秒庭院 风脊 泉州 始源外庭]
    STOPS=%w[景观车站 双河桥 北货场 温室遗迹 珊瑚码头 学院山 青金石水巷 旧货市场 零号站台 旧林道 环岛观测站 线圈竞技场 联盟接待处 控制室 学校档案馆 岁时之门 风脊营地 刺桐渡 白莲台]
    # M map landmark anchors in the region painting; interiors share a district.
    REGION={0=>[133,222],1=>[373,185],2=>[172,132],3=>[627,194],
            4=>[334,346],5=>[614,88],6=>[388,91],7=>[585,323],
            9=>[152,52],10=>[117,378],16=>[532,25]}
    # 19..28 belong to independent story reels. Never change those saved IDs.
    DISTRICTS[29,3]=%w[栖雾森林 断风岭 辉石洞]
    STOPS[29,3]=%w[杉木桥 山口石阶 水晶湖]
    WILDS={29=>'Pine',30=>'Peaks',31=>'Crystal'}.freeze
    OUTER={8=>0,11=>0,12=>1,13=>2,14=>5,15=>9,29=>3,30=>16,31=>16}
    def self.outer(z); OUTER.fetch(z,z); end
    def self.size(z); (11..14).cover?(z) ? [48,32] : [72,48]; end
    def self.scale(z); (11..14).cover?(z) ? 15 : 10; end
    def self.origin(z); [z%4*80+4,z/4*56+4]; end
    def self.position(z,u,v)
      x,y=origin(z)
      [x+(u.to_f/scale(z)).round,y+(v.to_f/scale(z)).round]
    end
    def self.area(x,y); (y.round/56)*4+x.round/80; end
    def self.legacy_area(x,y)
      return 8 if y>=160
      [[2,6,5],[0,1,3],[0,7,4]][((y.round-8)/48).clamp(0,2)][(x.round/64).clamp(0,2)]
    end

    SETS={}
    SET_MUSIC={
      19=>'Pine', 20=>'Copper', 21=>'Waves', 22=>'Triumph', 23=>'Reconnect',
      24=>'Mirage', 25=>'Crystal', 26=>'Smoke', 27=>'Pine', 28=>'Copper'
    }.freeze
    TILE_ZONES=([3,16,19,28]+WILDS.keys).freeze
    GRASS=Hash.new { |hash,z| hash[z]=[] }
    CAVERNS={}; CACHES={}
    def self.district?(z); z.is_a?(Integer) && z>=0 && !!LOC[z]; end
    LOC=[]; POINT={}; GATES=Array.new(DISTRICTS.size) { {} }
    SHAPES=[]; NESTS=[]; DETAIL=Array.new(DISTRICTS.size) { [] }
    here=nil
    File.foreach(File.join(__dir__,'routes.txt'),encoding:'UTF-8') do |line|
      cmd,*args=line.split
      next unless cmd && !cmd.start_with?('#')
      case cmd
      when 'room','set'
        here=args[0].to_i
        (cmd=='room' ? LOC : SETS)[here]=position(here,*args[1].split(',').map(&:to_i))
      when 'lane','floor','wall'
        radius=cmd=='lane' ? args.shift.to_i/2.0 : nil
        SHAPES << [here,cmd,radius,args.map { |p| p.split(',').map(&:to_i) }]
      when 'grass'
        # Closed rectangles in 32 px cells. The same bounds drive rustling and encounters.
        GRASS[here].concat(args.map { |arg| arg.split(',').map(&:to_i) })
      when 'cavern'
        CAVERNS[here]=args.map { |arg| arg.split(',').map(&:to_i) }
      when 'cache'
        pos,kind,name,detail=args
        CACHES[here] ||= []
        CACHES[here]<<[position(here,*pos.split(',').map(&:to_i)),kind,name,detail]
      else
        name=args.shift
        args.each do |arg|
          xy=position(here,*arg.split(',').map(&:to_i))
          case cmd
          when 'point'
            raise "Duplicate #{name}" if POINT[name.to_sym]
            POINT[name.to_sym]=xy
          when 'exit' then GATES[here][name.to_i]=xy
          when 'wild' then NESTS << [*xy,name]
          when 'draw' then DETAIL[here] << [*xy,name]
          else raise "Unknown #{cmd}"
          end
        end
      end
    end
    PADS={breaker:[POINT[:switch],POINT[:breaker]],relay:[POINT[:fuse],POINT[:relay]]}

    # Only used by the offline bake. The runtime reads the resulting bytes.
    class Plan
      def initialize
        @solid=Array.new(56*((SHAPES.map(&:first).max/4)+1)) { '1'*(80*4) }
        @surfaces={}
        @tilemaps={}
        @foreground=Scenery.read
        SHAPES.group_by(&:first).each do |z,shapes|
          floor=Surface.new
          shapes.each do |_,kind,r,pts|
            kind=='lane' ? floor.lane(pts,r) : floor.polygon(pts,kind=='wall' ? "\0" : "\1")
          end
          # Every address has a landing and a solid ground footprint. Keep
          # the perspective roof above this footprint for depth sorting.
          houses=STREETS.fetch(z,[])
          houses.each do |h|
            floor.polygon([[h.x-7,h.y+1],[h.x+7,h.y+1],[h.x+7,h.y+12],[h.x-7,h.y+12]],"\1")
          end
          if TILE_ZONES.include?(z)
            @tilemaps[z]={land:floor.pack,lanes:shapes.select { |s| s[1]=='lane' }.map { |s| s.last },
                          grass:GRASS[z],caverns:CAVERNS.fetch(z,[])}
            @foreground[z] ||= []
          end
          CAVERNS.fetch(z,[]).each do |x,y|
            # Leave the threshold open. The cliff behind the entrance is solid.
            floor.polygon(Scenery.rect(x,y-20,26,13),"\0")
          end
          @foreground[z].each do |item|
            floor.polygon(item['foot'],"\0") if item['foot']
          end
          @surfaces[z]=floor.pack
          pixels=Zlib.inflate(Base64.decode64(@surfaces[z]))
          ox,oy=City.origin(z); cell=City.scale(z); w,h=City.size(z)
          h.times do |j|
            w.times do |i|
              @solid[j+oy].setbyte(i+ox,48) if Surface.foot?(pixels,i*cell,j*cell)
            end
          end
        end
      end
      def export
        {foreground:@foreground,tilemaps:@tilemaps,surfaces:@surfaces,places:LOC,props:[],nests:NESTS,solid:@solid,tiles:@solid,zones:[],maze:[0]*4,scarf:[-1,-1]}
      end
    end
  end
end
if __FILE__==$0
  File.write('city.json',JSON.generate(Azure::City::Plan.new.export))
end
