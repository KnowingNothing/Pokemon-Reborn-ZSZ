# Map interactions share the normal dialogue, choices, saving and history.
# A landmark is drawn on the district chart only after actually finding it.
module Azure
  module City
    SITES={
      parcel:['一箱没寄出的药',:nurse],shoal:['回潮的鱼',:elder],
      amber:['封在石里的声音',:radio],stranger:['给陌生人的台阶',:radio],
      spool:['废邮筒',:elder], post:['夜巡包裹',:guard],
      roses:['一封水信',:gardener], echo:['联络站',:guard],
      coil:['没入水中的线圈',:radio], cinder:['灰里的车牌',:tech],
      seed:['空花盆',:gardener],seedling:['躲雨的花苗',:radio],
      melody:['灯塔守望人',:elder],gull:['湿羽毛',:radio],
      needle:['星图庭',:elder],tutor:['口哨课',:tech],winds:['钟楼下的唱片',:clerk],
      faces:['水里的脸',:kid],masked:['第二个摊主',:clerk],braid:['收摊的人',:clerk],
      clock:['停摆的母钟',:radio],root:['枯死的花根',:radio],ring:['菌环',:gardener],
      shadow:['水渠下的白影',:radio],prism:['空了的水槽',:radio],conch:['洞口的螺笛',:radio],
      dial:['环岛观测站',:elder],gloves:['旧拳套',:elder],blanket:['拼布袋',:nurse],
      reel:['停在明天的底带',:radio],letter:['温室手札',:radio],
      years:['失去的一分钟',:radio],seasons:['留在秋天的站牌',:radio],
      ice:['困在冰里的风铃',:radio],plume:['界碑上的字',:radio],sky:['观风台',:radio]
    }.freeze
    ASPECTS={coil: :electric,root: :grass,prism: :water,ice: :fire}
    CLOCK_KEYS=[:coil,:root,:prism]
    FINDINGS={
      coil_on: :coil,prism_on: :prism,root_on: :root,ice_on: :ice,
      ferryman: :conch,fox: :masked,foresight: :shadow,boxer: :gloves,
      seed_home: :seed,ages: :years,flight: :sky,wings: :sky
    }
    LOOT={fox:'zorua',foresight:'absol',boxer:'lucario',ferryman:'lapras',ages:'celebi',wings:'latias'}
    SITE_GROUPS=SITES.keys.group_by { |k| City.area(*POINT.fetch(k)) }.freeze
    SONG=[0,2,1,0]
    EXTRA_BEATS={}
    SITES.each { |k,(label,who)| EXTRA_BEATS[k]=[10,k,who,label] }
    FINDINGS.each do |k,site|
      label,who=SITES.fetch(site)
      EXTRA_BEATS[k]=[10,site,who,label+' · 后记']
    end
    EXTRA_BEATS[:years]<<:ages
    EXTRA_BEATS[:flight]<<:wings

    class Run < Game
      attr_reader :notes
      def sites(z=zone); SITE_GROUPS[z] || []; end
      def inspected?(id)
        done?(id) || FINDINGS.any? { |extra,site| site==id && done?(extra) }
      end
      def activated?(id); done?(:"#{id}_on"); end
      def ready_keys; CLOCK_KEYS.count { |id| activated?(id) }; end
      def landmark_id(key)
        case key
        when :masked then done?(:braid) ? :fox : key
        when :seed then done?(:seedling) ? :seed_home : key
        when :shadow then done?(:plume) ? :foresight : key
        when :gloves then done?(:volt) ? :boxer : key
        when :sky then done?(:wings) ? :wings : (activated?(:ice) ? :flight : key)
        when :years then done?(:ages) ? :ages : key
        when :conch then done?(:ferryman) ? :ferryman : key
        else ASPECTS[key] && activated?(key) ? :"#{key}_on" : key
        end
      end
      def finish_finding(id,pick,fresh)
        @notes=[] if id==:conch && pick==0
        return unless fresh
        if LOOT[id]
          recruit(LOOT[id])
          say("#{SPECIES.fetch(LOOT[id]).first}加入队伍。按 P 查看。",3.4)
        elsif [:post,:cinder,:ring].include?(id)
          @potions+=2;@balls+=3
          say('收到两瓶伤药和三个精灵球。')
          sound('Heal Bell')
        elsif [:seed_home,:blanket].include?(id)
          supply
          say('永久增加补给容量。队伍已休整。')
        elsif [:root_on,:coil_on,:prism_on].include?(id)
          say(ready_keys==3 ? '旧林道的门打开了。顺着树根往北走。' : "校时仪  #{ready_keys} / 3",3.5)
        end
      end
      def supply
        super
        @potions=[potions,8].max if done?(:blanket)
        @balls=[balls,12].max if done?(:seed_home)
      end
      def note_input(i)
        return unless notes
        unless i
          @notes=nil
          return
        end
        @notes<<i
        if notes.length==SONG.length
          if notes==SONG
            @notes=nil
            begin_event(:ferryman)
          else
            @notes=[]
            say('浪声盖过了笛声。再试一次，或按 Esc 离开。')
          end
        end
      end
      # Assist aim towards a nearby unsolved fixture when nobody is in combat.
      # The same obstruction, direction, type and range rules as a normal cast apply.
      def skill(slot)
        return super if event || battle? || battle_key
        key=ASPECTS.keys.find { |k| !activated?(k) && pet.at(*POINT[k])<3.8 }
        return super unless key
        mark=Actor.new('marker',*POINT[key],1,:trainer)
        original=@focus
        @focus=mark
        fired=super
        @windups.last[:fixture]=key if fired
        fired
      ensure
        @focus=original if mark
      end
      def resolve(source,area)
        super
        if battle_key==:gym && source.equal?(pet)
          @gym_moves+=1
          if @gym_moves%3==0 && @gym_moves<=15
            sound('lids')
            emit(:text,hero.x,hero.y-1,1.1,text:"应急灯 #{gym_lights} 排",color:0xffdc8c)
          end
        end
        key=area[:fixture]
        return unless key && !event && !activated?(key)
        marker=Actor.new('marker',*POINT.fetch(key),1,:trainer)
        return unless contains?(area,marker)
        if source.type==ASPECTS[key]
          begin_event(:"#{key}_on")
        else
          say("需要#{TYPES[ASPECTS[key]].first}属性。按 P 换伙伴，靠近目标按 J。")
        end
      end
    end
  end
end
