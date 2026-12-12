require 'json'
require_relative 'discoveries'
require_relative 'tides'
module Azure
  module City
    CHAPTERS=['序章   夜车','一   失踪的乘客','二   工厂的底带','三   铁管另一端',
              '四   黑曜石之根','五   旧线地图','六   十三个人','尾声   早班车','街坊委托','街谈','沿途发现','间章   门外的人']
    # chapter, location key, speaker on map, title / objective, next beat
    BEATS={
      night_message:[0,:wreck,:zhou,"读林舟从泉州发来的消息",:train],
      train:[0,:wreck,:ame,"留意阿满和姐姐的车票",:brake],
      brake:[0,:wreck,:ame,"听车底的回声",:crash],
      crash:[0,:wreck,:julia,"从车站废墟醒来",:wreck],
      wreck:[1,:wreck,:kid,"询问敲铁管的男孩",:hall],
      hall:[1,:hall,:ame,"把半张票交给艾米",:cain],
      cain:[1,:hallcourt,:cain,"和凯恩进行教学战",:cain_after],
      cain_after:[1,:hallcourt,:cain,"听凯恩说完",:depot],
      case:[1,:desk,:vic,"决定调查方向"],
      clinic:[1,:clinic,:vic,"寻找发抖的播音员",:fern],
      depot:[1,:depot,:cain,"检查北货场的底带",:fern],
      fern:[2,:fern,:julia,"与工厂外的三人会合",:breaker],
      breaker:[2,:breaker,:fern,"打开值班室的门",:factory],
      factory:[2,:factory,:sirius,"截住流星队",:ledger],
      ledger:[2,:factory,:aster,"决定值班簿的去向",:gym],
      gym:[2,:gym,:julia,"挑战朱莉娅",:volt],
      volt:[2,:gym,:julia,"第一枚徽章",:gate],
      gate:[3,:gate,:flo,"和弗洛琳娜调查树灾",:slum],
      slum:[3,:slum,:luo,"问问旧货市场的罗婶",:quay],
      quay:[3,:quay,:amaria,"陪罗婶走到珊瑚码头",:radio],
      radio:[3,:radio,:luo,"和地下的人取得联系"],
      retry:[3,:radio,:luo,"值班房的回声",:radio],
      answer:[3,:radio,:luo,"第七碗面",:park],
      park:[4,:park,:zero,"解救受困的巨蔓藤",:uplink],
      uplink:[4,:park,:lumi,"机器停转之后",:school],
      school:[5,:school,:flo,"在学校挑战弗洛琳娜",:canopy],
      canopy:[5,:school,:flo,"第二枚徽章",:archive],
      archive:[5,:archive,:fern,"调出旧铁路的档案",:arch],
      arch:[6,:arch,:kid,"在旧拱门前会合",:relay],
      relay:[6,:relay,:radio,"恢复地下站台照明",:shelter],
      shelter:[6,:shelter,:he,"沿着灯光寻找沈禾",:account],
      account:[6,:shelter,:he,"清点人数",:broadcast],
      broadcast:[6,:broadcast,:ame,"选择居民撤离路线"],
      east:[6,:public,:julia,"和朱莉娅守住东口",:last],
      west:[6,:private,:cain,"和凯恩掩护西口",:last],
      last:[6,:shelter,:he,"最后一位乘客",:home],
      home:[7,:return,:kid,"把票还给阿满"],
      after0:[7,:bench,:he,"拜访新候车室"],
      after1:[7,:shelter,:he,"探望夜间候车室"],
      iron_gate:[7,:tide_gate,:kid,"去旧拱门推开回潮铁门"],
      last_platform:[7,:return,:zhou,"回到站台，随林舟返乡"],
      bell:[8,:railman,:elder,"老师傅的旧车铃"],
      trade:[8,:market,:clerk,"去广场寻找车铃"],
      bell_done:[8,:railman,:elder,"把车铃交给老师傅"],
      light:[8,:stand,:clerk,"热了三次的饭盒"],
      short:[8,:light,:tech,"找到抄电表的小柯"],
      light_done:[8,:light,:tech,"夜市亮灯"],
      doctor:[9,:nurse,:nurse,"接受诊疗"],
      flowers0:[9,:flowers,:gardener,"路口的花摊"], flowers1:[9,:flowers,:gardener,"新开的花摊"],
      porter:[9,:ticket,:guard,"询问出行"],diner:[9,:stand,:clerk,"和摊主说话"],
      local:[9,:light,:tech,"询问街坊"], report0:[9,:ticket,:guard,"聊聊新闻"],
      report1:[9,:ticket,:guard,"聊聊通知"],bridge:[9,:quay,:amaria,"邀请蔚蓝岛的伙伴"]
    }.merge(EXTRA_BEATS).merge(TIDE_BEATS).freeze
    # Local trainer portraits and walking sheets have DIFFERENT indices.
    CAST={
      ame:["艾米",17,181],julia:["朱莉娅",15,93],cain:["凯恩",23,83],vic:["维多利亚",18,84],
      fern:["弗恩",29,91],flo:["弗洛琳娜",52,96],amaria:["阿玛莉亚",69,120],
      aster:["阿斯特",65,44],eclipse:["伊克莉普丝",66,45],sirius:["天狼星",67,15],
      zero:["ZEL  ·  泽罗",70,95],eve:["ZEL  ·  伊芙",70,95],lumi:["ZEL  ·  露米",70,95],
      kid:["阿满",19,3],he:["沈禾",50,17],guard:["车站值班员",9,87],
      luo:["罗婶",56,5],meteor:["流星队员",24,89],clerk:["摊主",44,56],
      tech:["小柯",8,85],gardener:["花商",34,8],nurse:["医护员",131,46],elder:["修车老师傅",37,37],
      ning:["许宁",40],zhou:["林舟",111],mum:["陈月琴",64],
      core:["归航"],aspect:["阿尔宙斯"],tide:["潮声"],dad:["林榕的声音"],
      radio:["车站广播"],you:["你"],:-=>[""]
    }.freeze
    COCAST={
      crash:%i[ame kid],wreck:[:julia],hall:[:cain],case:%i[cain ame],clinic:[:guard],
      fern:%i[flo kid],factory:%i[aster eclipse fern],ledger:%i[eclipse julia flo],
      gym:[:kid],volt:%i[kid flo],gate:[:vic],slum:[:vic],quay:[:cain],
      park:%i[vic flo amaria],school:[:fern],arch:%i[ame julia],shelter:[:elder],
      broadcast:%i[he guard luo],east:%i[meteor guard],west:%i[meteor he],
      home:%i[he ame],after0:[:kid],after1:[:kid]
    }
    # Scripted opponents stay separate from the island's collectible roster.
    FOES={
      voltorb:['霹雳电球',:electric],nidorino:['尼多力诺',:normal],solrock:['太阳岩',:rock],lunatone:['月石',:psychic],
      emolga:['电飞鼠',:electric],electrode:['顽皮雷弹',:electric],tangrowth:['巨蔓藤 · PULSE',:grass],
      cradily:['摇篮百合',:grass],magneton:['三合一磁怪',:electric],
      garbodor:['灰尘山',:dark],budew:['含羞苞',:grass],popplio:['球球海狮',:water]
    }.freeze
    FOE_LEVEL={'nidorino'=>6,'solrock'=>8,'lunatone'=>8,'emolga'=>9,'electrode'=>10}.freeze
    WAVES={
      cain:[[:nidorino,104]],
      factory:[[:solrock,150],[:lunatone,140]],gym:[[:emolga,100],[:electrode,218]],
      park:[[:tangrowth,410]],school:[[:cradily,285],[:leafeon,115]],
      east:[[:magneton,235],[:garbodor,230]],west:[[:houndour,220],[:garbodor,265]],
      years:[[:celebi,500]],flight:[[:latias,445]],
      short:[[:joltik,63],[:joltik,68]]
    }
    SUPPORT={factory: :voltorb,east: :emolga,west: :popplio}
    EVIDENCE={
      wreck:"半张铁路家属票",clinic:"播音员的证词",depot:"演习底带",
      ledger:["值班簿原件","值班簿拓片"],volt:"伏特徽章",answer:"沈禾的回音",
      uplink:["巨蔓藤的支撑","根系草图"],canopy:"树冠徽章",archive:"旧线图",
      bell_done:"疾风围巾",light_done:"夜市的灯"
    }
    ENDINGS=['写进地图的站','灯下留一席']
    def self.parse(file)
      scenes={}
      node=nil
      File.foreach(File.join(__dir__,file),encoding:'UTF-8') do |row|
        line=row.strip
        next if line.empty?
        if line.start_with?('[')
          node=scenes[line[1...-1].to_sym]={lines:[],options:[]}
        elsif line.start_with?('?')
          node[:options]=line[1..-1].split('|')
        else
          tag=value=nil
          if line.start_with?('@')
            gate,line=line[1..-1].split('|',2)
            tag,v=gate.split('.')
            value=Integer(v)
          end
          who,text=line.split(' ',2)
          cue=nil
          if text.start_with?('<')
            action,text=text[1..-1].split('> ',2)
            cue=action.to_sym
          end
          node[:lines]<<[who.to_sym,text,tag,value,cue]
        end
      end
      scenes
    end
    NIGHT_TRAIN=JSON.parse(File.read(File.join(__dir__,'night_train.json')))
    CUTS=NIGHT_TRAIN.fetch('scenes').transform_keys(&:to_sym).freeze
    CUT_MAPS=NIGHT_TRAIN.fetch('maps').freeze
    SCRIPT=parse('story.txt').merge(parse('trails.txt')).merge(parse('tides.txt')).merge(
      CUTS.transform_values do |cut|
        {lines:cut.fetch('shots').map { |shot| [(shot['who']||'-').to_sym,shot.fetch('text'),nil,nil,nil,shot] },
         options:cut.fetch('choices',[]).map { |c| c.fetch('text') }}
      end
    ).freeze
    def self.story_flags(record)
      record.each_with_object({}) do |(key,index),out|
        choices=CUTS.dig(key.to_sym,'choices')
        out.merge!(choices.fetch(index).fetch('set')) if choices
      end
    end
    def self.lines(key,record)
      flags=story_flags(record)
      SCRIPT.fetch(key)[:lines].select do |_,_,tag,value,_,shot|
        (!tag || record[tag]==value) && (!shot || (shot['if']||{}).all? { |k,v| flags[k]==v })
      end
    end
  end
end
