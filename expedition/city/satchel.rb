module Azure
  module City
    module Satchel
      TABS=%w[恢复药剂 精灵球 进化与携带物 重要物品].freeze
      ITEMS={
        'potion'=>[0,'伤药','为训练家和出战伙伴各恢复 52 点体力。'], 'super'=>[0,'好伤药','各恢复 100 点体力。'],
        'full'=>[0,'全满药','恢复全部体力并解除异常。'], 'para'=>[0,'解麻药','解除麻痹和行动限制。'],
        'antidote'=>[0,'解毒药','清除中毒与持续伤害。'], 'revive'=>[0,'活力碎片','倒下时自动碎裂，让伙伴以一半体力重新参战。'],
        'ball'=>[1,'精灵球','适合虚弱的野生伙伴。'], 'great'=>[1,'超级球','比普通球更容易收服。'],
        'ultra'=>[1,'高级球','为难以收服的伙伴准备。'], 'dusk'=>[1,'黑暗球','入夜或在地下铁路，收服几率翻倍。'],
        'thunder'=>[2,'雷之石','皮卡丘和伊布可以借它进化。'], 'fire'=>[2,'火之石','让适合的伙伴进化。'],
        'water'=>[2,'水之石','让适合的伙伴进化。'], 'lightball'=>[2,'电气球','皮卡丘携带时招式伤害翻倍。'],
        'scarf'=>[2,'疾风围巾','训练家装备后，闪避冷却缩短至 1.2 秒。'], 'seed'=>[2,'奇迹种子','草系招式威力增加 20%。'],
        'charcoal'=>[2,'木炭','火系招式威力增加 20%。'], 'drop'=>[2,'神秘水滴','水系招式威力增加 20%。'],
        'ticket'=>[3,'半张打孔车票','接缝有一道半月缺口。沿着折痕，还能摸到一层起毛的纸。'],
        'print'=>[3,'阿满的拓片','铅笔灰留下一个零。旧线穿过黑曜石公园，直达珊瑚码头。'],
        'badge'=>[3,'伏特徽章','背面刻着道馆改作避难点的那个雨夜。'],
        'voice'=>[3,'林舟的录音笔','两短三长的敲击声，和泉州家里碗碰碗的声音存在同一轨上。'],
        'sketch'=>[3,'大木博士的折角画本','同一棵树画了两次，两张纸上的枝杈朝向相反。'],
        'receipt'=>[3,'归航回执单','记录着这趟车最终抵达的地方。']
      }.freeze
      STONES={'雷之石'=>'thunder','火之石'=>'fire','水之石'=>'water'}.freeze
      WEAR=%w[lightball seed charcoal drop].freeze
      # Hand-placed within the authored walking masks of the corresponding district.
      PARCELS={ruin_cache:[0,379,279,{'super'=>2,'great'=>2}], hall_cache:[12,343,329,{'para'=>2,'seed'=>1}],
               depot_cache:[2,285,269,{'dusk'=>3,'charcoal'=>1}], workshop_cache:[13,601,282,{'water'=>1,'drop'=>1}],
               gym_cache:[11,555,355,{'revive'=>1,'ultra'=>1,'full'=>1,'antidote'=>2}],
               root_cache:[3,380,223,{'fire'=>1,'thunder'=>1}]}.freeze
      def campaign?; !respond_to?(:owner); end
      def pack
        training['pack'] ||= {'stock'=>{},'quick'=>['potion','ball'],'parcels'=>[]}
      end
      def valid_state?(s)
        return false unless super
        tr=s.fetch('training',{})
        return false unless tr.fetch('partners',{}).values.all? { |p| (!p['held'] || WEAR.include?(p['held'])) && (0..4).include?(p.fetch('stages',0)) }
        p=tr['pack']
        return true unless p
        p.is_a?(Hash) && p['stock'].is_a?(Hash) &&
          p['stock'].all? { |id,n| ITEMS.key?(id) && n.is_a?(Integer) && n>=0 } &&
          p['quick'].is_a?(Array) && p['quick'].size==2 &&
          p['quick'].each_with_index.all? { |id,i| ITEMS.key?(id) && ITEMS[id][0]==i && id!='revive' } &&
          p['parcels'].is_a?(Array) && (p['parcels']-PARCELS.keys.map(&:to_s)).empty? &&
          [nil,false,true].include?(p['wear_scarf'])
      end
      def count_item(key)
        return potions if key=='potion'
        return balls if key=='ball'
        return 1 if case key
          when 'ticket' then done?(:train)
          when 'print','badge' then done?(:volt)
          when 'voice' then done?(:greet) || done?(:shelter)
          when 'sketch' then endings.key?('twin') || endings.key?('return_rift') || pending.fetch('return_rift',{}).fetch('act',0)>2
          when 'receipt' then endings.key?('return_train')
          when 'scarf' then done?(:bell_done)
        end
        pack['stock'].fetch(key,0)
      end
      def spend_item(key)
        return false unless count_item(key)>0
        case key
        when 'potion' then @potions-=1
        when 'ball' then @balls-=1
        else pack['stock'][key]=count_item(key)-1
        end
        @saving=true
      end
      def quick_item(category); pack['quick'][category]; end
      def cycle_item(category)
        choices=ITEMS.keys.select { |id| ITEMS[id][0]==category && id!='revive' && count_item(id)>0 }
        return if choices.empty?
        id=choices[((choices.index(quick_item(category))||-1)+1)%choices.size]
        pack['quick'][category]=id; @saving=true
        say("#{category==0 ? 'Q' : 'E'}　#{ITEMS[id][1]} ×#{count_item(id)}",1.6)
      end
      def bind_item(key)
        cat=ITEMS.fetch(key)[0]
        return false unless cat<2 && key!='revive' && count_item(key)>0
        pack['quick'][cat]=key; @saving=true
      end
      def equip_item(id,key)
        return false unless bag.key?(id) && (key.nil? || (WEAR.include?(key) && count_item(key)>0))
        old=train(id)['held']
        return false if old==key
        pack['stock'][old]=count_item(old)+1 if old
        spend_item(key) if key
        train(id)['held']=key; @saving=true
      end
      def scarf?; campaign? ? pack.fetch('wear_scarf',done?(:bell_done)) && count_item('scarf')>0 : super; end
      def heal
        return super unless campaign?
        key=quick_item(0)
        return super if key=='potion'
        return false if time<item_at || count_item(key)==0
        targets=[hero,pet].select do |a|
          (a.hp<a.max && %w[super full].include?(key)) || (a.stun>time && %w[para full].include?(key)) ||
            (a.ailment && %w[antidote full].include?(key))
        end
        return false if targets.empty?
        spend_item(key); @item_at=time+1.65; hero.pose!(:mend,time,0.68)
        targets.each do |a|
          a.hp=[a.max,a.hp+100].min if key=='super'
          a.hp=a.max if key=='full'
          a.ailment=nil if %w[antidote full].include?(key)
          a.stun=-1 if %w[para full].include?(key)
        end
        emit(:remedy,hero.x,hero.y,0.68,who:targets,source:hero);sound('Healing Pulse');true
      end
      def rescue_party
        if campaign? && pet.hp<=0 && hero.hp>0 && spend_item('revive')
          pet.hp=pet.max/2;pet.immune=time+1.0;say('活力碎片恢复了伙伴的体力。');return
        end
        super
      end
      def city_parcels
        return [] unless campaign? && !house
        PARCELS.select { |key,(z,*)| z==zone && !pack['parcels'].include?(key.to_s) }.keys
      end
      def parcel_location(key)
        @parcel_spots||={}
        @parcel_spots[key]||=world.nearest(*City.position(*PARCELS.fetch(key).first(3)))
      end
      def station
        normal=super
        return normal if normal || !campaign? || house || battle?
        city_parcels.find { |key| (xy=parcel_location(key)) && hero.at(*xy)<1.65 }
      end
      def instruction(id); PARCELS.key?(id) ? '拾取物资球' : super; end
      def interact
        id=station
        return super unless PARCELS.key?(id)
        return if event || battle?
        loot=PARCELS.fetch(id).last
        loot.each { |k,n| pack['stock'][k]=count_item(k)+n }
        pack['parcels']<<id.to_s; @saving=true; sound('badge')
        say(loot.map { |k,n| "#{ITEMS[k][1]} ×#{n}" }.join('　'),3)
      end
      ECOLOGY=[
        ['S01','夜市索罗亚',[:braid,:fox]],['S02','老师傅旧车铃',[:bell,:trade,:bell_done]],
        ['S03','风脊拉帝亚斯',[:ice_on,:flight,:wings]],['S04','潮汐岛拉普拉斯',[:melody,:ferryman]],
        ['S05','静秒庭院时拉比',[:coil_on,:root_on,:prism_on,:years,:ages]]
      ].freeze
      def ecology_goal(i)
        ECOLOGY.fetch(i).last.find { |key| !done?(key) }
      end
      def item_bonus(source)
        id=source.id; item=partner_record(id)['held']
        return 2.0 if id=='pikachu' && item=='lightball'
        {grass:'seed',water:'drop',fire:'charcoal'}[source.type]==item && item ? 1.2 : 1.0
      end
      def recruitable(w)
        return super unless campaign?
        weak=w.hp<w.max*0.40 || w.stun>time || (w.ailment && w.ailment[1]>time)
        weak && !w.trial && !bag.key?(w.id) && (!w.down || w.down+12>time)
      end
      def capture
        return super unless campaign?
        return false if time<item_at
        w=capture_target; ball=quick_item(1)
        unless w && count_item(ball)>0
          say("需要靠近体力低于 40% 或处于异常的野生伙伴。#{ITEMS[ball][1]} ×#{count_item(ball)}");return false
        end
        multiplier={'ball'=>1.0,'great'=>1.42,'ultra'=>1.8,'dusk'=>(zone==8 || !morning? ? 2.0 : 1.0)}.fetch(ball)
        success=w.down || rand < [(0.57+0.45*(0.4-w.hp.to_f/w.max).clamp(0.0,0.4)+(w.stun>time ? 0.12 : 0))*multiplier,1].min
        spend_item(ball);@item_at=time+2.65
        hero.face(w.x-hero.x,w.y-hero.y);hero.pose!(:toss,time,0.66)
        emit(:capture,hero.x,hero.y,2.65,to:[w.x,w.y],target:w,id:w.id,dir:w.dir,heading:w.heading,success:!!success,ball:ball)
        w.cast=nil
        if success
          award(w) unless w.down
          w.down=time; w.hp=0;w.aggro=nil
          @bag[w.id]=max_hp(w.id)
          train(w.id)['sex']=(w.home[0]+w.home[1]).round.even? ? 'male' : 'female' if w.id=='ralts'
        else
          w.stun=time+2.4
        end
        true
      end
    end
    Run.prepend(Satchel)
  end
end
