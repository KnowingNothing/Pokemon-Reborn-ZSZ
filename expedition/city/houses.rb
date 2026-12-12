module Azure
  module City
    class RoomGrid < World
      attr_reader :origin,:home,:furniture,:evidence,:marker,:object_name,:host,:entry,:style,:interior
      def initialize(home,street)
        @home=home;@street=street
        ox,oy=City.origin(home.zone)
        @origin=home.w ? [ox+34,oy+24] : [home.x,home.y]
        @style=%w[home shop hall office].index(home.kind)
        @interior=case home.title
                  when /钟表|花钟/ then 1
                  when /急救帐|红帆|探险公会/ then 8
                  when /药|诊|医|急救/ then 4
                  when /祖厝|番客|南音|渡西|渡东|燕尾瓷|香铺|海丝/ then 9
                  when /神|庙|祠|殿|祭/ then 6
                  when /校|图书|档案|读书|石阶书/ then 11
                  when /温室|种|育苗|花屋|园务|花器|苗圃|树屋/ then 10
                  when /炉|工具|焊|机修|修索|铁|蒸汽|修缮|泵房|齿轮|验煤/ then 7
                  when /塔|航|船员|观测|水文|测绘|信号/ then 3
                  else home.zone==17 && home.w ? 9 : [0,5,2,3].fetch(@style)
                  end
        side=(home.x+home.y).even? ? 1 : -1
        theme=case home.title
              when /钟|表|琴|弦|校|乐房/ then 'clock'
              when /船|潮|灯塔|帆|风|泊|港|舵|测|信号/ then 'chart'
              when /药|诊|花|种|园|苗|育|温室/ then 'plant'
              when /织|染|绣|衣|缝|戏|伞|布/ then 'loom'
              when /神|庙|祠|殿|祖厝|祭/ then 'shrine'
              else %w[bunk shelves archive chart].fetch(@style)
              end
        sizes={'bunk'=>[2.4,2.18],'shelves'=>[3.6,1.7],'archive'=>[3.35,1.5],
               'chart'=>[3.65,1.72],'clock'=>[1.92,1.38],'plant'=>[3.4,1.5],
               'loom'=>[3.5,1.6],'shrine'=>[3.4,2.1]}
        # Leave a continuous aisle from the front door to both the staffed
        # counter and the piece of evidence. Furniture owns its footprint.
        desk_x=side*(3.6+home.x%3*0.55)
        desk_y=-2.5+home.y%3*0.55
        host_x=-side*(3.8+home.y%4*0.58)
        @furniture=[['desk',desk_x,desk_y,3.6,1.52],['case',-side*7,-6,3.6,1.25],
                    [theme,side*6.6,-6,*sizes.fetch(theme)],['bench',-side*7.4,1.7,2.7,1.0]]
        if ['hall','shop'].include?(home.kind)
          @furniture<<['bench',side*8.5,2.9,2.7,1.0]
        end
        @host=point(host_x,-2.8);@entry=point(0,6.4)
        place_evidence(home,theme,side)
        @places=street.places;@props=@nests=[];@chunks={};@maze=[-100,-100,-100,-100];@width=street.width;@height=street.height
      end
      def place_evidence(home,theme,side)
        clue=home.clue
        # Take the player to the place named in the testimony. Approach from
        # the accessible side of its footprint; the gleam sits on the object.
        display=nil
        if clue.match?(/窗|墙上|墙面|墙壁|梁上|洞壁|内壁/)
          @object_name='窗边和墙上的痕迹'
          @evidence=point(0,-6.55);@marker=[*point(0,-7.64),1.65]
        elsif clue.match?(/门后|门框|门槛|门扇|门把|门闩|门拱/)
          @object_name='入口旁的痕迹'
          @evidence=point(side*3.55,6.35);@marker=[*point(side*3.55,7.05),0.75]
        else
          furnishings={'clock'=>[/钟|表背|摆锤/,'钟表'],'bunk'=>[/床|枕|被/,'床边的物件'],
                       'chart'=>[/透镜|灯头|海图|地图|图纸|罗盘/,'测绘台'],
                       'shrine'=>[/供|祭|神龛|蹄印/,'供台'],'loom'=>[/布|线|丝|缎/,'织机'],
                       'plant'=>[/苗|花|枝|种|叶/,'培植架'],'shelves'=>[/货架|货物|玻璃罐/,'货架'],
                       'archive'=>[/簿|档|卷|柜|册/,'档案柜']}
          match,name=furnishings[theme]
          if match && clue.match?(match)
            display=theme;@object_name=name
          elsif clue.match?(/柜|书架|书页|架上|货架|书脊/)
            display='case';@object_name='柜架上的物件'
          else
            display='desk';@object_name='桌上的物件'
          end
          _,x,y,_,d=furniture.find { |f| f[0]==display }
          @evidence=point(x,y+d/2+0.69)
          height={'clock'=>3.25,'case'=>2.4,'shrine'=>2.05,'archive'=>2.1}.fetch(display,1.38)
          @marker=[*point(x,y+d/2),height]
        end
      end
      def point(dx,dy); [origin[0]+dx,origin[1]+dy]; end
      def zone(_x,_y); home.zone; end
      def wet?(_x,_y); false; end
      def floor_space(_x,_y); 0.48; end
      def open?(x,y); walk?(x,y); end
      def walk?(x,y)
        u=x-origin[0];v=y-origin[1]
        u.abs<=11.62 && v.between?(-7.53,7.52) &&
          furniture.none? do |_,a,b,w,d|
            # The shoe contact is an ellipse. Clear the desk edge and bench feet
            # while still allowing the player to round the corners.
            dx=[(u-a).abs-w/2,0].max
            dy=[(v-b).abs-d/2,0].max
            (dx/0.32)**2+(dy/0.18)**2<1
          end
      end
      def nearest(x,y)
        return [x,y] if walk?(x,y)
        ([x.round-3,origin[0]-11].max..[x.round+3,origin[0]+11].min).flat_map do |u|
          (y.round-3..y.round+3).map { |v| [u,v] if walk?(u,v) }.compact
        end.min_by { |u,v| (x-u)**2+(y-v)**2 }
      end
      def trail(a,goal,count)
        root=[a.x.round,a.y.round];q=[root];prev={root=>nil}
        q.each do |x,y|
          break if [x,y]==goal
          [[x+1,y],[x-1,y],[x,y+1],[x,y-1]].each do |p|
            next if prev.key?(p) || !walk?(*p)
            prev[p]=[x,y];q<<p
          end
        end
        return [] unless prev.key?(goal)
        out=[];p=goal
        until p==root
          out<<p;p=prev[p]
        end
        out.reverse.take(count)
      end
    end
    module Homes
      attr_reader :house,:visits,:room_text,:room_choice
      def initialize(world,power={},saved=nil)
        @street_grid=world;@visits={};@doors={}
        if saved && saved['homes']
          log=saved.fetch('homes')
          raise '无法读取住户记录' unless log.is_a?(Hash) && log.all? { |id,v| ALL_HOMES.key?(id) && [0,1,2,3].include?(v) }
          @visits=log.dup
        end
        super
        if saved && (inside=saved['inside'])
          home=ALL_HOMES.fetch(inside.fetch('id'))
          enter_house(home,inside['xy'])
        end
      end
      def snapshot
        state=super
        state[:homes]=visits.dup unless visits.nil? || visits.empty?
        if house
          state[:x],state[:y]=@threshold
          state[:inside]={id:house.id,xy:[hero.x,hero.y]}
        end
        state
      end
      def door(home)
        @doors ||= {}
        @doors[home.id] ||= begin
          if home.w
            ox,oy=City.origin(home.zone);c=City.scale(home.zone).to_f
            point=[ox+home.x/c,oy+(home.y+3)/c]
          else
            point=[home.x,home.y+1.0]
          end
          raise "门前缺少落脚点 #{home.id}" unless @street_grid.walk?(*point)
          point
        end
      end
      def street_addresses
        city? ? STREETS.fetch(zone,[]) : ISLAND_HOMES.values.select { |h| h.zone==zone }
      end
      def nearest_home
        return if house || event || battle? || battle_key
        street_addresses.select do |h|
          xy=door(h)
          hero.at(*xy)<=1.55 && @street_grid.walk_segment?(hero.x,hero.y,*xy)
        end.min_by { |h| hero.at(*door(h)) }
      end
      def enter_house(home,position=nil)
        return false if house || event || battle? || battle_key || !street_addresses.include?(home)
        @threshold=door(home)
        @visits[home.id]||=0
        @house=home;@world=RoomGrid.new(home,@street_grid);@near=[];@wanted=@walking=@focus=@locked=nil
        @roaming_escort=@escort; @escort=nil
        pet.form=pet.aqua_until=nil;@form_used=false
        clear_actions;@ground.clear;@fx.clear
        xy=position if position.is_a?(Array) && position.size==2 && position.all? { |n| n.is_a?(Numeric) && n.finite? } && world.walk?(*position)
        move_party(*(xy || world.entry))
        [-1,1].each do |side|
          px=hero.x+side*2.15;py=hero.y-0.2
          next unless world.walk?(px,py) && contact_free?(pet,px,py,nearby_bodies(pet,4))
          pet.x=px;pet.y=py;break
        end
        @saving=true;true
      end
      def leave_house
        return false unless house
        @house=@room_text=@room_choice=nil
        @world=@street_grid;@escort=@roaming_escort
        clear_actions;@ground.clear;@fx.clear
        move_party(*@threshold);stage_escort if @escort
        @entered=time;@saving=true;true
      end
      def room_action
        case station
        when :door_out then leave_house
        when :inspect_desk
          @visits[house.id]=1 if @visits[house.id].to_i<1
          @room_text=[house.title,house.clue];@room_choice=false;@saving=true
        when :ask_resident
          state=@visits[house.id]
          relative=street_addresses.find { |h| h!=house && @visits[h.id]==2 }
          message=case state
                  when 1 then house.account
                  when 2 then '上次你替我把那段话写回了街区记录。我还留着你读给我听的那一页。'
                  when 3 then '谢谢你替我留在这里。想听的话，我还愿意亲口给你讲一遍。'+house.account
                  else '先看看'+world.object_name+'吧。等你看过，我再从头说。'
                  end
          message+="　#{relative.resident}把你的事告诉过我。" if relative && state.to_i==0
          witnesses=(LINKS[house.id]||[]).select { |other,_| @visits[other]==2 }
          message=witnesses.last[1] if [2,3].include?(state) && !witnesses.empty?
          @room_text=[house.resident,message];@room_choice=state==1
        end
      end
      def finish_room_words(publish=nil)
        if @room_choice && !publish.nil?
          @visits[house.id]=publish ? 2 : 3;@saving=true
        end
        @room_text=@room_choice=nil
      end
      def refresh
        return @near=[] if house
        super
      end
      def discover
        super unless house
      end
      def tick(dt,keys={})
        return super unless house
        return if room_text
        room_tick(dt,keys)
      end
      def room_tick(dt,keys)
        @walking=nil if keys[:walk] && keys[:walk]!=[0,0]
        inside=keys.dup; use=inside.delete(:use)
        inside[:follow_gap]=[inside[:follow_gap] || 0,2.05].max
        Game.instance_method(:tick).bind(self).call(dt,inside)
        room_action if use
      end
      def station
        return super unless house
        spots=[[:door_out,world.entry,1.25],[:inspect_desk,world.evidence,1.9],[:ask_resident,world.host,2.0]]
        at=spots.map { |action,xy,r| [hero.at(*xy),action,r] }.select { |d,_,r| d<=r }.min_by(&:first)
        at && at[1]
      end
      def instruction(id)
        return '调查'+world.object_name if house && id==:inspect_desk
        {door_out:'回到街上',ask_resident:'和住户交谈'}.fetch(id) { super }
      end
      def region; house ? house.title : super; end
    end
    Run.prepend(Homes)
    class IslandRun < Game
      include PointWalking
      prepend Homes
      def walk_to(x,y); house ? super : false; end
      def event; nil; end
      def battle_key; nil; end
      def move_party(x,y)
        @wanted=@walking=nil
        hero.x=x; hero.y=y
        together;reset_camera;refresh
      end
    end
  end
end
