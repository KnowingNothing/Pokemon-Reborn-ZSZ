# The public overlay contains only identifiers and real-time balancing. Battle
# power and character, trainer, item and audio assets come from the local game.
require_relative 'evolution'
require_relative 'field_moves'
module Azure
  PLACES = %w[蔚蓝营地 花信林海 炽叶峡谷 霜晶山 雷鸣遗迹 潮汐海岸]
  LEGENDS = {2=>"moltres", 3=>"articuno", 4=>"zapdos"}
  AVATARS = %w[boy girl nb boy2 girl2 nb2]
  ISLAND_SPECIES = {
    "pikachu"=>["皮卡丘", :electric], "bulbasaur"=>["妙蛙种子", :grass],
    "cyndaquil"=>["火球鼠", :fire], "mudkip"=>["水跃鱼", :water],
    "eevee"=>["伊布", :normal], "shinx"=>["小猫怪", :electric],
    "mareep"=>["咩利羊", :electric], "leafeon"=>["叶伊布", :grass],
    "ralts"=>["拉鲁拉丝", :psychic], "vulpix"=>["六尾", :fire],
    "growlithe"=>["卡蒂狗", :fire], "houndour"=>["戴鲁比", :dark],
    "geodude"=>["小拳石", :rock], "glaceon"=>["冰伊布", :ice],
    "cubchoo"=>["喷嚏熊", :ice], "sneasel"=>["狃拉", :dark],
    "joltik"=>["电电虫", :electric], "abra"=>["凯西", :psychic],
    "lotad"=>["莲叶童子", :water], "vaporeon"=>["水伊布", :water],
    "moltres"=>["火焰鸟", :fire], "articuno"=>["急冻鸟", :ice],
    "zapdos"=>["闪电鸟", :electric], "mew"=>["梦幻", :psychic]
  }
  CITY_SPECIES={
    "magnemite"=>["小磁怪",:electric],"zorua"=>["索罗亚",:dark],"lapras"=>["拉普拉斯",:water],"absol"=>["阿勃梭鲁",:dark],
    "lucario"=>["路卡利欧",:normal],"celebi"=>["时拉比",:grass],"latias"=>["拉帝亚斯",:psychic]
  }
  ISLAND_ROSTER=ISLAND_SPECIES.merge(Evolution::SPECIES.reject { |id,_| %w[froakie frogadier greninja pawmi pawmo pawmot zoroark].include?(id) }).freeze
  SPECIES=ISLAND_SPECIES.merge(CITY_SPECIES).merge(Evolution::SPECIES).freeze
  POOLS = [
    %w[eevee shinx mareep ralts], %w[leafeon ralts lotad eevee],
    %w[growlithe vulpix houndour geodude], %w[glaceon cubchoo sneasel geodude],
    %w[abra shinx joltik mareep], %w[lotad vaporeon eevee joltik]
  ]
  TYPES = {
    fairy:["妖精",0xffa9ce,"薄雾","薄雾回复己方的体力",[:dark]],
    electric:["电", 0xffd75c, "电流", "电流减速，遇水会扩散并麻痹对手", [:water]],
    grass:["草", 0x9be46e, "芳草", "芳草为己方恢复体力，缠住敌人", [:water,:rock]],
    fire:["火", 0xff8550, "余火", "余火持续灼伤敌人，遇芳草扩大", [:ice,:grass]],
    water:["水", 0x5fcfff, "积水", "积水减速并灭火，可接电系或冰系招式", [:fire,:rock]],
    normal:["一般", 0xffe1ad, "气旋", "气旋会短暂减速敌人", []],
    dark:["恶", 0xb2a1e3, "暗影", "暗影持续侵蚀敌人的体力", [:psychic]],
    psychic:["超能", 0xfb97d1, "念场", "念场恢复己方体力并减速敌人", []],
    ice:["冰", 0x91eefb, "冰面", "冰面大幅减速，遇水会冻结目标", [:grass]],
    rock:["岩石", 0xedb97c, "碎石", "碎石使敌人移动缓慢", [:ice,:fire]]
  }
  # Groups are shared by element. J targets a small area, K pierces a line,
  # L makes a long-lived zone. Actual cooldowns are independent per partner.
  MOVES = {
    fairy:[[:FAIRYWIND,"妖精之风"],[:DAZZLINGGLEAM,"魔法闪耀"],[:MISTYTERRAIN,"薄雾场地"]],
    electric:[[:THUNDERSHOCK,"电击"],[:THUNDERBOLT,"十万伏特"],[:DISCHARGE,"放电"]],
    grass:[[:MAGICALLEAF,"魔法叶"],[:RAZORLEAF,"飞叶快刀"],[:PETALBLIZZARD,"落英缤纷"]],
    fire:[[:EMBER,"火花"],[:FLAMETHROWER,"喷射火焰"],[:HEATWAVE,"热风"]],
    water:[[:WATERPULSE,"水之波动"],[:WATERGUN,"水枪"],[:SURF,"冲浪"]],
    normal:[[:TACKLE,"撞击"],[:QUICKATTACK,"电光一闪"],[:SWIFT,"高速星星"]],
    dark:[[:BITE,"咬住"],[:NIGHTSLASH,"暗袭要害"],[:DARKPULSE,"恶之波动"]],
    psychic:[[:CONFUSION,"念力"],[:PSYBEAM,"幻象光线"],[:PSYCHIC,"精神强念"]],
    ice:[[:ICESHARD,"冰砾"],[:ICEBEAM,"冰冻光束"],[:BLIZZARD,"暴风雪"]],
    rock:[[:ROCKTHROW,"落石"],[:ROCKBLAST,"岩石爆击"],[:ROCKSLIDE,"岩崩"]]
  }
  MOVE_NAMES=MOVES.values.flatten(1).to_h.merge(KIT.values.flatten(1).map { |id,name,*_| [id,name] }.to_h).merge(POISONSTING:'毒针',FLAMEWHEEL:'火焰轮',AQUARING:'水流环',WATERSHURIKEN:'飞水手里剑',BABYDOLLEYES:'圆瞳').freeze
  SOUNDS = {
    fairy:["Heal Bell","Healing Pulse","Heal Bell"],
    electric:%w[Thundershock Thunderbolt1 Thunderbolt2], grass:["Magical Leaf1","Razor Leaf1","Petal Blizzard1"],
    fire:["Ember","Flamethrower","Flame Burst"], water:["Water Pulse","Water Pulse2","Muddy Water"],
    normal:["Bite","Quick Attack","Quick Attack"], dark:["Bite","Night Slash1","Dark Pulse1"],
    psychic:["Confusion","Psyshock1","Psyshock2"], ice:["Ice Ball1","Ice Beam","Blizzard"],
    rock:["Rock Throw1","Rock Throw2","Rock Slide"]
  }
  FIELD_CUES=(SOUNDS.values.flatten+['Heal Bell','Healing Pulse','Explosion']).uniq.freeze
  CD = [0.84, 3.6, 7.8]
  RANGE = [4.8, 6.2, 4.2]
  SIGNS = [
    "灯塔熄灭后，三只守护者就没再回来过。向东试试招式，用 M 查看它们的位置。",
    "白色小兽常在花下等候。有人看见它守着三枚褪色的羽毛。",
    "谷底仍有余火。先让水系伙伴淋湿地面，再换电系伙伴接招。",
    "山口风雪不断。看准红圈，空格闪避，趁急冻鸟收翼时反击。",
    "石柱藏不住雷光。躲开红色长条，别在电流里久留。",
    "海员日志的最后一行写着：当三种羽色重聚，灯塔会为迷路的船再次亮起。"
  ]
end
