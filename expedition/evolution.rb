require 'json'
module Azure
  module Evolution
    DATA=JSON.parse(File.read(File.join(__dir__,'evolutions.json')))
    SPECIES=DATA.fetch('species').transform_values { |name,type| [name,type.to_sym] }.freeze
    ROUTES=DATA.fetch('routes').freeze
    BATTLE=DATA.fetch('battle').freeze
    FORMS=BATTLE.values.flatten(1).to_h.freeze
    def self.descendants(id)
      (ROUTES[id]||[]).flat_map { |to,_| [to]+descendants(to) }
    end
    def self.starter_present?(id,bag,trained)
      bag.key?(id) || (trained.include?(id) && descendants(id).any? { |child| bag.key?(child) })
    end
  end
  class Game
    attr_reader :training
    def new_training
      {'partners'=>{},'credits'=>0,'evolved'=>[],'stones'=>[]}
    end
    def partner_record(id)
      training['partners'][id] || {}
    end
    def train(id)
      training['partners'][id] ||= {}
    end
    def training_level(id)
      [1+partner_record(id).fetch('xp',0)/24,100].min
    end
    def train_battle
      p=train(pet.id); p['xp']=p.fetch('xp',0)+48
      p['claw_level']=true if pet.id=='sneasel' && p['claw'] && !Time.now.hour.between?(6,17)
      p['next_step_level']=true if pet.id=='pawmo' && p.fetch('steps',0)>=1000
      training['credits']+=1
    end
    def record_walk(d)
      return unless pet.id=='pawmo' && d>0
      p=train(pet.id);p['steps']=[p.fetch('steps',0)+d,1000].min
    end
    def evolution_options(id)
      out=(Evolution::ROUTES[id]||[]).map { |to,r| [:evolve,to,SPECIES.fetch(to)[0],r] }
      (Evolution::BATTLE[id]||[]).each { |to,name| out<<[:equip_form,to,name,nil] }
      out<<[:claw,'sneasel','携带锐利之爪',nil] if id=='sneasel'
      out<<[:fairy,'eevee','学习／忘记圆瞳',nil] if id=='eevee'
      if campaign? && id=='pikachu' && !partner_record(id)['refused']
        out << [:stay,id,'摇头，保留皮卡丘',nil]
      end
      out
    end
    def evolution_rule(id,option)
      kind,to,_,rule=option
      p=partner_record(id); bond=p.fetch('bond',0); credits=training['credits']
      return [count_item('thunder')>0,'保留雷之石，获得可以携带的电气球'] if kind==:stay
      if kind==:evolve && campaign? && (stone=City::Satchel::STONES[rule]) && !bag.key?(to)
        return [count_item(stone)>0 || credits>=2,"#{rule} ×#{count_item(stone)}　或用 2 训练点兑换"]
      end
      return [!p['claw'] && credits>=2,p['claw'] ? '已携带，等夜间升级' : "兑换锐利之爪 2 点（现有 #{credits}）"] if kind==:claw
      return [true,p['fairy'] ? '已学会圆瞳 · J 使用' : '传授妖精招式 · J 使用'] if kind==:fairy
      if kind==:equip_form
        if to=='greninja_ash'
          return [bond>=3,"牵绊变身 · 抚摸 #{[bond,3].min}/3 次，亲自击倒对手后共鸣"]
        end
        key=city? ? badge_count>0 : !flags.empty?
        owned=training['stones'].include?(to)
        return [key && (owned || credits>=3),"#{key ? '已获钥石' : '首枚徽章／羽毛授予钥石'} · #{owned ? '已有专属超级石' : "专属超级石 3 点（现有 #{credits}）"}"]
      end
      return [false,'艾路雷朵需要雄性奇鲁莉安'] if to=='gallade' && p.fetch('sex','male')!='male'
      return [false,'这位进化后的伙伴已经在队内'] if bag.key?(to)
      day=Time.now.hour.between?(6,17)
      case rule
      when Integer then [training_level(id)>=rule,"伙伴等级 #{training_level(id)} / #{rule}"]
      when 'dayfriend','nightfriend','fairyfriend'
        clock=rule=='dayfriend' ? day : rule=='nightfriend' ? !day : !!p['fairy']
        desc={'dayfriend'=>'本机白昼 06–18 时','nightfriend'=>'本机夜间 18–06 时','fairyfriend'=>'学会妖精招式圆瞳'}[rule]
        [bond>=3 && clock,"亲密互动 #{[bond,3].min}/3 次 · #{desc}"]
      when 'walklevel'
        [!!p['next_step_level'],"同行 #{p.fetch('steps',0).to_i}/1000 步后，再赢一场提升等级"]
      when 'nightclaw' then [!!p['claw_level'],'携带锐利之爪，在本机夜间升级']
      else [credits>=2,"兑换并使用#{rule} 2 点（现有 #{credits}）"]
      end
    end
    def develop(id,option)
      return false if !bag.key?(id) || battle? || (respond_to?(:owner) && owner && !campaign?)
      return false unless evolution_options(id).include?(option) && evolution_rule(id,option)[0]
      kind,to,_,rule=option
      p=train(id)
      case kind
      when :stay
        p['refused']=true;pack['stock']['lightball']=count_item('lightball')+1
        equip_item(id,'lightball');say('皮卡丘摇了摇头，把电气球抱进怀里。')
      when :claw then p['claw']=true;training['credits']-=2
      when :fairy then p['fairy']=!p['fairy']
      when :equip_form
        if to!='greninja_ash' && !training['stones'].include?(to)
          training['credits']-=3;training['stones']<<to
        end
        p['attuned']=to
      when :evolve
        stone=City::Satchel::STONES[rule] if campaign?
        paid=stone && spend_item(stone)
        training['credits']-=2 if !paid && rule.is_a?(String) && !%w[dayfriend nightfriend fairyfriend walklevel nightclaw].include?(rule)
        hp=heart(id); @bag.delete(id); @bag[to]=hp
        @clocks[to]=@clocks.delete(id) || [time]*3
        training['evolved']|=[id]
        training['partners'][to]=training['partners'].delete(id)
        train(to).delete('attuned')
        train(to).delete('offered_level')
        train(to)['stages']=train(to).fetch('stages',0)+1 if campaign?
        if pet.id==id
          clear_actions;pet.clear_expression;pet.id=to;pet.max=max_hp(to);pet.hp=[hp,pet.max].min
          settle_contacts
          emit(:metamorphosis,pet.x,pet.y,1.15,color:TYPES[pet.type][1],name:pet.name)
        end
      end
      @saving=true
      sound('Heal Bell')
      true
    end
    def attuned
      partner_record(pet.id)['attuned']
    end
    def change_form(bond=false)
      form=attuned
      return false unless form && !@form_used && !pet.form && (bond || battle?) && (form=='greninja_ash')==bond
      @calm_since=nil
      pet.form=form; @form_used=true; @form_until=time+(bond ? 3600 : 28)
      settle_contacts
      emit(:metamorphosis,pet.x,pet.y,1.10,color:bond ? 0x77e7ff : 0xffb8ea,name:Evolution::FORMS.fetch(form))
      sound('Healing Pulse');true
    end
    def form_tick(key)
      if battle?
        @calm_since=nil
        change_form if key
      else
        @calm_since||=time
        if time-@calm_since>=1.25
          pet.form=nil; @form_used=false
        end
      end
      pet.form=nil if pet.form && (pet.hp<=0 || time>=@form_until)
    end
    def move_for(a,slot)
      id=a.is_a?(String) ? a : a.id
      type=a.is_a?(String) ? SPECIES.fetch(id)[1] : a.type
      return [:AQUARING,'水流环'] if slot==2 && %w[vaporeon manaphy popplio].include?(id)
      return [:WATERSHURIKEN,'飞水手里剑'] if id=='greninja' && slot==0
      return [:BABYDOLLEYES,'圆瞳'] if id=='eevee' && slot==0 && partner_record(id)['fairy'] && (a.is_a?(String) || a==pet)
      if campaign?
        return (slot==1 ? [:POISONSTING,'毒针'] : [:TACKLE,'撞击']) if id=='nidorino'
        return [:FLAMEWHEEL,'火焰轮'] if id=='quilava' && slot==0
        return kit(id)[slot].first(2) if kit(id)
      end
      MOVES.fetch(type).fetch(slot)
    end
  end
end
