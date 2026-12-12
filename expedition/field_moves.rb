module Azure
  # Each entry describes the playable move, its individual clock, and its element.
  KIT={
    'pikachu'=>[[:THUNDERSHOCK,'电击',0.8,:electric],[:QUICKATTACK,'电光一闪',3.5,:normal],[:THUNDERBOLT,'十万伏特',7.5,:electric]],
    'bulbasaur'=>[[:VINEWHIP,'藤鞭',0.9,:grass],[:LEECHSEED,'寄生种子',5.0,:grass],[:RAZORLEAF,'飞叶快刀',7.0,:grass]],
    'cyndaquil'=>[[:EMBER,'火花',0.8,:fire],[:SMOKESCREEN,'烟幕',5.0,:fire],[:FLAMETHROWER,'喷射火焰',7.5,:fire]],
    'mudkip'=>[[:WATERGUN,'水枪',0.8,:water],[:MUDSHOT,'泥巴射击',4.5,:rock],[:WATERPULSE,'水之波动',7.5,:water]],
    'zorua'=>[[:NIGHTSLASH,'暗袭要害',0.9,:dark],[:SUBSTITUTE,'幻影替身',6.0,:dark],[:NIGHTDAZE,'暗黑爆破',8.0,:dark]],
    'eevee'=>[[:TACKLE,'撞击',0.7,:normal],[:CHARM,'撒娇',5.0,:fairy],[:SWIFT,'高速星星',7.0,:normal]]
  }.freeze
  KIN={'raichu'=>'pikachu','ivysaur'=>'bulbasaur','venusaur'=>'bulbasaur','quilava'=>'cyndaquil',
       'typhlosion'=>'cyndaquil','marshtomp'=>'mudkip','swampert'=>'mudkip','zoroark'=>'zorua'}.freeze
  PASSIVES={'pikachu'=>'静电','bulbasaur'=>'茂盛','cyndaquil'=>'猛火','mudkip'=>'激流','zorua'=>'幻觉','eevee'=>'适应力'}.freeze
  RESISTS={electric:%i[electric grass],grass:%i[fire grass],fire:%i[fire water rock],water:%i[grass water],
           ice:%i[water fire ice],psychic:%i[psychic],fairy:%i[fire],dark:%i[dark fairy],normal:%i[rock]}.freeze
  class Game
    def kit(id); KIT[KIN.fetch(id,id)]; end
    def move_cd(id,slot); campaign? && kit(id) ? kit(id)[slot][2] : CD.fetch(slot); end
    def move_element(a,slot)
      return :normal if a.id=='nidorino'
      row=kit(a.id) if campaign?
      row ? row[slot][3] : a.type
    end
    def apply_move_status(source,a,move,g)
      case move
      when :THUNDERSHOCK
        a.stun=time+1.25 if rand < 0.25
      when :EMBER,:FLAMETHROWER
        a.ailment=[:burn,time+3.6,source] if move==:FLAMETHROWER || rand<0.30
      when :LEECHSEED then a.ailment=[:seed,time+5,source]
      when :SMOKESCREEN then a.ailment=[:blind,time+5,source]
      when :MUDSHOT then a.ailment=[:mud,time+4,source]
      when :CHARM then a.weakened_until=time+7
      when :POISONSTING then a.ailment=[:poison,time+4,source]
      end
      if [:QUICKATTACK,:WATERGUN,:TACKLE].include?(move)
        move(a,g[:ux],g[:uy],0.30)
      end
    end
  end
end
