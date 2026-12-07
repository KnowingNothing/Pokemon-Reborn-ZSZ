# Each painting has its own hand-traced floor. The simulation uses a single
# packed grid (for movement & collision); only paired doorways connect rooms.
# World-map coordinates are separate and follow the geography of the bay.
require 'json'
module Azure
  module City
    DISTRICTS=%w[下橄榄石区 蛋白石区 橄榄石区 黑曜石公园 珊瑚港 缟玛瑙区 青金石区 南黑曜石区 地下铁路网 玛珂斯森林 潮汐岛 电系道馆 联盟大厅 苔水工厂 训练家学校 静秒庭院 风脊 泉州 始源外庭]
    STOPS=%w[景观车站 双河桥 北货场 温室遗迹 珊瑚码头 学院山 青金石水巷 旧货市场 零号站台 旧林道 环岛观测站 线圈竞技场 联盟接待处 控制室 学校档案馆 岁时之门 风脊营地 刺桐渡 白莲台]
    # M map landmark anchors in the region painting; interiors share a district.
    REGION={0=>[133,222],1=>[373,185],2=>[172,132],3=>[627,194],
            4=>[334,346],5=>[614,88],6=>[388,91],7=>[585,323],
            9=>[152,52],10=>[117,378],16=>[532,25]}
    OUTER={8=>0,11=>0,12=>1,13=>2,14=>5,15=>9}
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
        @solid=Array.new(56*((LOC.size+SETS.size+3)/4)) { '1'*(80*4) }
        SHAPES.each { |z,k,r,pts| trace(z,k,r,pts) }
      end
      def trace(z,k,r,pts)
        ox,oy=City.origin(z)
        cell=City.scale(z)
        w,h=City.size(z)
        segments=pts.each_cons(2).to_a
        segments<<[pts.last,pts.first] unless r
        h.times do |j|
          w.times do |i|
            u=i*cell;v=j*cell
            if r
              ok=segments.any? do |(a,b),(c,d)|
                x=c-a;y=d-b
                t=(((u-a)*x+(v-b)*y).to_f/[1,x*x+y*y].max).clamp(0,1)
                (u-a-t*x)**2+(v-b-t*y)**2<=r*r
              end
            else
              ok=segments.count do |(a,b),(c,d)|
                (b>v)!=(d>v) && u<(c-a)*(v-b).to_f/(d-b)+a
              end.odd?
            end
            @solid[j+oy].setbyte(i+ox,k=='wall' ? 49 : 48) if ok
          end
        end
      end
      def export
        {places:LOC,props:[],nests:NESTS,solid:@solid,tiles:@solid,zones:[],maze:[0]*4,scarf:[-1,-1]}
      end
    end
  end
end
if __FILE__==$0
  File.write('city.json',JSON.generate(Azure::City::Plan.new.export))
end
