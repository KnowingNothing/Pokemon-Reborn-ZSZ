module Azure
  class Game
    def scarf?
      x,y=world.scarf
      @opened.include?(y*world.width+x)
    end
    def region
      world.in_maze?(hero) ? '花信迷宫' : PLACES[zone]
    end
    def objective
      return '岛屿获救  ·  探索尚未到访的地方' if bag.key?('mew')
      return '去潮汐海岸，在灯塔前按 F' if flags.size==3
      "三色羽毛  #{flags.size} / 3    ·    向守护者发出挑战"
    end

    def discover
      world.places.each_with_index do |(x,y),i|
        next if @beacons.include?(i) || hero.at(x,y)>6
        @beacons << i
        @saving=true
        say("#{PLACES[i]}的信标已点亮。打开地图就能传送到这里。",3.8)
        sound("Heal Bell")
      end
    end

    def station
      result,best=nil,2.6
      world.each_prop(hero.x,hero.y,3) do |p|
        x,y,i=p
        next if i<8 || (i==14 && opened.include?(y*world.width+x))
        d=hero.at(x,y)
        if d<best
          best=d;result=p
        end
      end
      result
    end

    def instruction(prop)
      case prop[2]
      when 8 then '营地休整'
      when 9 then flags.include?(zone) ? '回顾羽毛的记忆' : "挑战#{SPECIES[LEGENDS.fetch(zone)][0]}"
      when 10 then flags.size==3 && !bag.key?('mew') ? '点亮灯塔' : '调查灯塔'
      when 11 then '调查石门'
      when 12 then '更换外观'
      when 13 then '阅读路标'
      when 14 then prop[0,2]==world.scarf ? '打开围巾宝箱' : '打开宝箱'
      when 15 then '恢复与补给'
      end
    end

    def interact
      prop=station
      return unless prop
      x,y,i=prop
      return say("先离开交战区域。") if battle?
      case i
      when 8,15
        supply
        emit(:switch,hero.x,hero.y,0.9,color:0x92ffe0)
        sound("Healing Pulse")
        say("队伍体力已恢复，伤药和精灵球已补给。")
      when 9
        if flags.include?(zone)
          say("羽色未褪。#{SPECIES[LEGENDS[zone]][0]}已经成为你的伙伴。")
        else
          summon(zone)
        end
      when 10
        if flags.size==3 && !bag.key?("mew")
          recruit("mew")
          say("三色羽毛点亮了灯塔。梦幻从光里走出来，加入了探险队。",6)
          emit(:switch,x,y,1.2,color:0xffd9ed)
          emit(:reunion,x,y,5.8)
          @pin=nil
        else
          say(bag.key?("mew") ? "远方传来船笛声，船队已经安全返航。" : "石槽里缺了三枚羽毛。去峡谷、雪山和遗迹找守护者。",5)
        end
      when 11
        say(scarf? ? '石门上刻着两行字。让风穿过林海，让羽毛飞向灯塔。' :
          '往西进入花信迷宫。左上方房间藏着疾风围巾，小心成群结队的宝可梦。',6.5)
      when 13
        say(SIGNS[zone],6)
      when 12
        @avatar=(@avatar+1)%AVATARS.size
        say("已更换外观，伙伴手册里也可以切换。")
      when 14
        opened << y*world.width+x
        @potions+=2; @balls+=2
        emit(:switch,x,y,0.66,color:0xffd979)
        sound("Heal Bell")
        if [x,y]==world.scarf
          say("获得疾风围巾！闪避冷却永久缩短到 1.25 秒。",5.2)
        else
          say("找到了 2 瓶伤药和 2 个精灵球。")
        end
      end
      @saving=true
    end

    def summon(i)
      x,y=world.places.fetch(i)
      @wild.reject! { |w| w.trial }
      w=Actor.new(LEGENDS.fetch(i),x+2,y,306+flags.size*52,:wild)
      w.aggro,w.trial,w.ready=true,i,time+0.9
      @wild << w
      refresh
      @locked=w
      sound(SOUNDS[w.type][2])
      emit(:switch,w.x,w.y,0.85,color:TYPES[w.type][1])
      say("#{w.name}现身！躲开预警，留意地面。",2.5)
    end

    def supply
      @potions=[6,potions].max; @balls=[8,balls].max
      hero.hp=hero.max
      bag.each_key { |id| bag[id]=max_hp(id) }
      pet.hp=pet.max
      @saving=true
    end

    def travel(i)
      return false unless !battle? && beacons.include?(i)
      land(i)
      say("已到达#{PLACES[i]}，队伍已休整。")
      true
    end

    def land(i)
      pet.clear_expression
      pet.form=pet.aqua_until=nil; @form_used=false
      clear_actions
      hero.x,hero.y=world.places.fetch(i).map(&:to_f)
      hero.dir=0
      together
      [hero,pet].each { |a| a.immune=time+1; a.stun=a.hit=-1 }
      @ground.clear; @fx.clear; @focus=@note=nil
      @wild.reject! { |w| w.trial }
      @wild.each { |w| reset_wild(w) if w.aggro }
      reset_camera
      refresh
      supply
      sound("Healing Pulse")
      emit(:switch,hero.x,hero.y,0.88,color:0x77fff0)
    end

    def recruit(id)
      @bag[id]=max_hp(id)
      @saving=true
      sound("Heal Bell")
    end

    def award(w)
      train_battle
      old=level
      @xp += w.trial ? 112 : 24
      if level>old
        pet.max=max_hp(pet.id)
        pet.hp=[pet.hp+36,pet.max].min
        emit(:text,pet.x,pet.y-1.15,1.35,text:"等级提升！",color:0xffec98)
      end
      @saving=true
    end

    def finish(w)
      w.down=time; w.cast=w.aggro=nil
      award(w)
      if w.trial
        flags << w.trial
        recruit(w.id)
        @pin=([3,2,4]-flags).first || 5
        emit(:switch,w.x,w.y,1.2,color:TYPES[w.type][1])
        say("获得第 #{flags.size} 枚羽毛！#{w.name}加入了探险队。#{flags.size==3 ? '去灯塔吧。' : ''}",5)
      elsif !bag.key?(w.id)
        say("靠近#{w.name}，按 E 可在 12 秒内收服。")
      end
    end

    def heal
      return false if time<item_at
      if potions<=0
        say(city? ? '在 M 地图返回去过的城区，可以补足伤药。' : '没有伤药了，去信标补给或找宝箱。'); return false
      end
      party=[hero,pet].select { |a| a.hp<a.max }
      if party.empty?
        say("队伍体力已满。"); return false
      end
      @potions-=1; @item_at=time+1.65
      hero.face(pet.x-hero.x,pet.y-hero.y) unless party==[hero]
      hero.pose!(:mend,time,0.68)
      emit(:remedy,hero.x,hero.y,0.68,who:party,source:hero)
      party.each do |a|
        n=[52,a.max-a.hp].min
        a.hp+=n
        emit(:text,a.x,a.y-1,0.84,text:"+#{n}",color:0x9bffaf)
        emit(:switch,a.x,a.y,0.43,color:0x82ffb5)
      end
      sound("Healing Pulse")
      @saving=true
    end

    def recruitable(w)
      !bag.key?(w.id) && !w.trial && w.hp<=w.max*0.5 && (!w.down || w.down+12>time)
    end
    def capture_target
      candidates=near.select { |w| recruitable(w) && w.distance(hero)<=5.5 && world.sight?(hero.x,hero.y,w) }
      candidates.include?(locked) ? locked : candidates.min_by { |w| w.distance(hero) }
    end
    def capture
      return false if time<item_at
      w=capture_target
      unless w && balls>0
        say(balls==0 ? '没有精灵球了，请先补给。' : '靠近未收服的伙伴，体力降到一半或击败后投球。')
        return false
      end
      award(w) unless w.down
      @balls-=1; @item_at=time+1.15
      hero.face(w.x-hero.x,w.y-hero.y)
      hero.pose!(:toss,time,0.66)
      emit(:ball,hero.x,hero.y,0.88,to:[w.x,w.y],id:w.id,dir:w.dir,heading:w.heading)
      w.down=time; w.hp=0; w.cast=w.aggro=nil
      recruit(w.id)
      train(w.id)['sex']=(w.home[0]+w.home[1]).round.even? ? 'male' : 'female' if w.id=='ralts'
      say("#{w.name}加入了探险队！打开伙伴手册 P 可以上阵。")
      true
    end
  end
end
