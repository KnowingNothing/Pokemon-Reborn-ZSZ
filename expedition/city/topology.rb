# Shared by the offline ground painter, the navigation tests and the game.
require 'json'
module Azure
  module City
    DISTRICTS=%w[下橄榄石区 蛋白石区 橄榄石区 黑曜石区 珊瑚区 缟玛瑙区 青金石区 南黑曜石区 地下铁路网]
    STOPS=%w[景观车站 联盟大厅 苔水工厂 黑曜石公园 珊瑚码头 训练家学校 青金石广场 旧货市场 零号站台]
    LOC=[[32,80],[96,80],[32,32],[160,80],[160,128],[160,32],[96,32],[96,128],[30,176]]
    # All targets are standing locations, not building centres.
    POINT={
      wreck:[36,80], hall:[96,78], desk:[99,79], hallcourt:[92,83],
      clinic:[67,81], depot:[55,53], fern:[37,36], breaker:[27,32], factory:[32,29],
      gym:[32,55], gate:[135,81], slum:[95,126], quay:[155,131], radio:[165,130],
      park:[160,78], school:[160,30], archive:[166,32], arch:[65,104],
      entrance:[31,175], relay:[52,176], shelter:[74,176], broadcast:[87,176],
      public:[94,176], private:[75,172], return:[34,79], ticket:[42,78], bench:[96,30],
      stand:[99,130], light:[119,129], railman:[28,84], nurse:[65,79],
      flowers:[152,83], market:[93,34]
    }.freeze
    PADS={breaker:[[24,32],[27,32]], relay:[[52,179],[52,176]]}
    class Plan
      W=192
      H=192
      def initialize
        @tiles,@solid,@zones=3.times.map { Array.new(H) { '0'*W } }
        @props,@nests=[],[]
        @rng=Random.new(919)
        H.times do |y|
          W.times do |x|
            z= y>=160 ? 8 : [2,6,5,0,1,3,0,7,4][[[(y-8)/48,0].max,2].min*3+x/64]
            ink=surf(x,y)
            @zones[y][x]=z.to_s
            @tiles[y][x]=ink
            @solid[y][x]='1' if ['~','#'].include?(ink)
          end
        end
        anchors
        furnish
      end
      def surf(x,y)
        if y>=160
          return '#' unless x.between?(20,105) && y.between?(168,182)
          return '~' if y<170 && x.between?(37,65)
          return 't' if y==181
          return 'b'
        end
        return '~' if y>=152 || y<7 || x<3 || x>=189
        return '~' if (x<67 && y>=115) || (x>=131 && y>=135 && !x.between?(158,162))
        return 'd' if x>=155 && y>=135
        return 't' if x<=45 && y==78
        return 'c' if x.between?(20,43) && y.between?(51,62)
        return 'c' if x.between?(149,170) && y.between?(28,39)
        return 'v' if x.between?(148,173) && y.between?(71,85)
        # Continuous avenues divide smaller blocks. Crosswalks connect the plazas.
        dx=(x%32-16).abs; dy=((y+4)%24-12).abs
        dy=12-dy # y=20, 44, 68 ... are the streets
        return '.' if dx<=2 || dy<=2
        return 'p' if dx==3 || dy==3
        return 'b'
      end
      def add(i,x,y,w=1,h=1,variant=0)
        @props << [x,y,i,w,variant]
        (y-h+1..y).each do |v|
          (x-w/2..x+w/2).each { |u| @solid[v][u]='1' }
        end
      end
      def anchors
        # Facades 0..8 and furnishings 9..24. City landmarks occupy their own courtyards.
        add(0,31,76,11,5);add(1,96,76,11,5);add(2,32,27,11,5)
        add(3,32,52,9,5);add(4,159,74,9,5);add(5,160,28,11,5)
        add(8,161,125,9,5);add(6,96,27,9,5);add(7,96,124,7,4)
        add(9,39,78,5,2);add(9,22,78,5,2)
        add(14,24,80);add(14,42,81)
        add(18,36,78);add(18,40,82);add(20,38,84);add(20,26,81)
        add(23,29,84);add(22,101,84,3,2);add(22,91,32,3,2)
        add(12,66,78,3,2);add(11,70,81,3,2);add(15,54,52);add(19,57,53)
        add(15,24,31);add(15,27,31);add(19,36,27);add(19,40,34,3,2)
        add(14,40,28);add(14,25,55);add(14,39,55)
        add(11,100,128,3,2);add(11,90,128,3,2);add(7,117,126,5,3)
        add(10,65,102,5,3);add(20,62,104);add(20,67,106)
        add(9,29,181,5,2);add(14,32,173);add(10,29,172,3,2)
        add(15,51,179);add(15,51,176);add(24,86,174,3,2)
        add(12,70,174,3,2);add(7,77,170,5,2);add(23,77,178)
        add(24,162,76);add(19,155,127);add(15,166,129);add(14,158,133)
        add(15,167,30);add(23,98,30)
        add(12,38,54);add(12,102,78);add(12,92,126);add(12,152,32)
        # Roots and barricades disappear from collision and scenery after the park.
        [[136,77],[136,78],[136,79],[138,83],[139,83],[151,77],[152,77],[151,78],
         [155,74],[165,74],[168,80],[168,81],[163,85],[155,85]].each { |x,y| add(17,x,y) }
        # Keep the wide plazas legible, but light their entrances.
        [[26,77],[35,77],[26,84],[91,78],[101,78],[26,29],[38,29],[155,30],[165,30],
         [156,127],[167,126],[120,127],[93,32],[63,80],[33,172],[44,170],[58,174],[80,174],[96,172]].each do |x,y|
          add(13,x,y) if @solid[y][x]=='0'
        end
        # Service lanes and a series of short platforms with room for fights.
        [37,46,59,65,81,97].each do |x|
          add(19,x,178)
          add(x%2==0 ? 14 : 18,x+1,172)
        end
      end
      def room(x,y,w,h,margin)
        (y-h+1-margin..y+margin).all? do |v|
          (x-w/2-margin..x+w/2+margin).all? do |u|
            u>=1 && v>=1 && u<W && v<H && @solid[v][u]=='0'
          end
        end
      end
      def reserved(x,y,w,h,offset)
        (POINT.values+LOC+PADS.values.flatten(1)).any? do |u,v|
          (u-x).abs<=w/2+offset && v>=y-h-offset && v<=y+offset
        end
      end
      def furnish
        (16..151).step(24) do |bottom|
          [bottom-9,bottom].each do |y|
            (0..192).step(32) do |left|
              [-8,0,8].each do |off|
                x=left+off
                next unless room(x,y,7,5,1) && !reserved(x,y,7,7,3)
                ward=@zones[y][x].to_i
                i=ward==7 || (ward==0 && @rng.rand(3)==1) ? 7 : 6
                add(i,x,y,7,5,1+@rng.rand(7))
              end
            end
          end
        end
        7.step(186,3) do |x|
          11.step(148,3) do |y|
            next if !room(x,y,1,1,1) || reserved(x,y,1,3,2)
            ink=@tiles[y][x]
            chance=@rng.rand(20)
            if ink=='p' && chance<12
              add(chance<4 ? 13 : 21,x,y)
            elsif ink=='b' && chance<3
              add([19,21,23][chance],x,y)
            elsif ink=='.' && chance==0 && room(x,y,3,1,1)
              add(16,x,y,3)
            end
          end
        end
        # Wild encounters mostly in alleys, away from all fixed scenes.
        11.step(181,15) do |cx|
          13.step(147,14) do |cy|
            20.times do
              x=cx+@rng.rand(-4..4); y=cy+@rng.rand(-4..4)
              next unless room(x,y,3,2,0) && !reserved(x,y,1,1,9) && @tiles[y][x]!='.'
              @nests << [x,y,@rng.rand(1..999)]
              break
            end
          end
        end
      end
      def export
        {places:LOC,nests:@nests,props:@props,tiles:@tiles,solid:@solid,zones:@zones,maze:[0,0,0,0],scarf:[-1,-1]}
      end
    end
  end
end
if __FILE__==$0
  data=Azure::City::Plan.new.export
  File.write('city.json',JSON.generate(data))
  File.open('layout.txt','w') { |f| [:tiles,:solid,:zones].each { |key| f.puts(data.fetch(key)) } }
end
