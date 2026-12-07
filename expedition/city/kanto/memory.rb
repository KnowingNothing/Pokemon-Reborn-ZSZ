require_relative 'scripts'
require_relative 'witnesses'

module Azure
  module City
    # Identity keys refer to individuals. A masked face / childhood name can
    # resolve to one person for the narrator, but not yet for the observer.
    module Memory
      # Direction matters. "trace" is neither personal recall nor acquaintance.
      ENCOUNTERS={
        'ash'=>[%i[ash chu hooh_tv],%i[ash delia oak],%i[ash misty]],
        'brock'=>[%i[ash brock misty b_onix]],'misty'=>[%i[misty m_corsola m_gyarados]],
        'red'=>[%i[red blue game_oak],%i[red game_giovanni],%i[red cave_mewtwo]],
        'dawn'=>[%i[dawn d_piplup mesprit]], 'serena'=>[%i[serena ash],%i[serena s_fox]],
        '1998'=>[%i[new_mewtwo new_mew copychu copycat],%i[new_mewtwo boss]],
        '1999'=>[%i[ash lugia_orange],%i[ash misty tracey],%i[ash jessie james rocket_meowth]],
        '2000'=>[%i[molly crystal_entei delia],%i[ash brock misty molly]],
        '2001'=>[%i[sam ash brock misty chu celebi]],
        '2002'=>[%i[ash latias_canals latios_canals],%i[misty ash brock]],
        '2003'=>[%i[ash brock may max jirachi]],'2004'=>[%i[deoxys_green deoxys_purple ray_laRousse]],
        '2005'=>[%i[lucario_tree aaron],%i[ash lucario_tree tree_mew]],
        '2006'=>[%i[may manaphy ash]],'2007'=>[%i[ash dawn brock darkrai_towers],%i[dialga palkia darkrai_towers]],
        '2008'=>[%i[ash dawn brock shaymin giratina],%i[giratina dialga]],
        '2009'=>[%i[aspect ash chu brock dawn d_piplup],%i[aspect damos],%i[aspect giratina dialga palkia]],
        '2010'=>[%i[zorua_crown zoroark_crown celebicrown],%i[ash brock dawn zorua_crown]],
        '2011b'=>[%i[ash_black black_victini black_zekrom]],
        '2011w'=>[%i[ash_white white_victini white_reshiram]],
        '2012'=>[%i[ash keldeo kyurem]],'2013'=>[%i[ash city_mewtwo red_genesect]],
        '2014'=>[%i[diancie serena ash clemont bonnie]],'2015'=>[%i[ash serena hoopa]],
        '2016'=>[%i[volcanion magearna ash serena]],
        '2017'=>[%i[alt alt_chu alt_hooh marshadow]],
        '2018'=>[%i[alt alt_chu zeraora_fula],%i[alt lugia_fula]],
        '2020'=>[%i[koko dada alt alt_chu]]
      }
      # These encounters occur in this game only if witnessed in this slot.
      LIVE={
        'landing'=>[%i[lin zhou aspect]], 'ages'=>[%i[lin celebi]],
        'wings'=>[%i[lin latias_ridge]],
        'twin'=>[%i[lin ash red brock misty dawn serena zhou],%i[aspect red lin ash brock dawn]],
        'postmarks'=>[%i[lin ash delia chu],%i[lin misty m_corsola],%i[lin dawn d_piplup mesprit],%i[mum zhou lin]],
        'fold'=>[%i[ash oak lin celebi]],'dish'=>[%i[lin rocket_meowth delia jessie james]],
        'cage'=>[%i[lin ash boss new_mewtwo lance]],'water'=>[%i[lin misty ash latias_canals]],
        'knot'=>[%i[lin serena ash diancie]],'rest'=>[%i[lin zhou dawn cynthia]],
        'umbrella'=>[%i[lin ash brock dawn aspect]],
        'shoulder'=>[%i[lin ash alt chu alt_chu]],
        'hearing'=>[%i[lin boss game_giovanni red lance cynthia]]
      }
      # Post-film original backstories exist BEFORE they come to light.
      SECRET={
        'dish'=>[%i[rocket_meowth delia]],'cage'=>[%i[boss lance]],
        'rest'=>[%i[cynthia rong mum]]
      }
      def self.edge?(groups,a,b)
        groups.any? { |group| group.include?(a) && group.include?(b) }
      end
      # 'at' asks about one source, not publication order or player progress.
      # New Island and the mountain reunion have different memory states.
      def self.recall(from,to,facts,at=nil)
        at='1998' if at=='2019'
        from=:game_giovanni if from==:game_boss
        to=:game_giovanni if to==:game_boss
        if from==:boss && to==:new_mewtwo
          return ['cage',:remembers] if (!at || at=='cage') && facts.key?('cage')
          return ['1998',:trace] if at=='1998'
          return ['returns',:trace] if !at || at=='returns'
        end
        if (!at || at=='2001') && from==:oak && [:ash,:brock,:misty,:celebi].include?(to)
          return ['2001',:remembers]
        end
        if [:ash,:chu,:brock,:misty,:jessie,:james,:rocket_meowth].include?(from) &&
           [:new_mewtwo,:copycat,:copychu].include?(to)
          # They can meet again later. The experience at New Island stays lost.
          return ['returns',:remembers] if (!at || at=='returns') && (to==:new_mewtwo ||
            (from==:rocket_meowth && to==:copycat) || (from==:chu && to==:copychu))
          return ['1998',:trace] if !at || at=='1998'
        end
        return ['1998',:remembers] if (!at || at=='1998') && from==:new_mewtwo && [:ash,:chu,:misty,:brock].include?(to)
        [ENCOUNTERS,SECRET,LIVE].each do |table|
          table.each do |key,groups|
            next if at && at!=key
            next if table.equal?(LIVE) && !facts.key?(key)
            return [key,:remembers] if edge?(groups,from,to)
          end
        end
        [nil,:unverified]
      end
      def self.recognition(progress)
        out={}
        out['met_three']=1 if %i[ash brock dawn chu].all? { |guest| recall(:aspect,guest,progress)[1]==:remembers }
        {met_ash:[:aspect,:ash],met_lin:[:aspect,:lin],met_celebi:[:celebi,:lin],
         met_red:[:aspect,:red],met_boss:[:red,:game_giovanni],met_fox:[:diancie,:serena],
         met_meowth:[:delia,:rocket_meowth],met_quena:[:ash,:new_mewtwo],met_lance:[:boss,:lance],met_ridge:[:lin,:latias_ridge]}.each do |k,pair|
          out[k.to_s]=1 if recall(*pair,progress)[1]==:remembers
        end
        out
      end
    end

    class Run
      attr_reader :album
      def read_album(state)
        @album=(state && state['stories']) || {'v'=>1,'ends'=>{},'pending'=>{},'quotes'=>{}}
        raise '无法识别列传' unless album['v']==1 && %w[ends pending quotes].all? { |f| album[f].is_a?(Hash) }
        %w[ends pending].each do |f|
          album[f].each do |id,entry|
            s=Stories::ALL.fetch(id)
            raise '列传章节无效' unless entry['known'].is_a?(Hash) && entry['pick'].is_a?(Integer) &&
              entry['pick'].between?(0,[s.cues.map { |a| a.options.size-1 }.max,0].max)
            if f=='pending'
              n=entry.fetch('act')
              raise '列传进度无效' unless n.is_a?(Integer) && n.between?(0,s.cues.size-1) &&
                entry['page'].is_a?(Integer) && entry['page']>=0 && entry['xy'].is_a?(Array) &&
                entry['xy'].size==2 && entry['xy'].all? { |v| v.is_a?(Numeric) && v.finite? } &&
                [true,false].include?(entry['spoken']) && SPECIES.key?(entry['pet'])
            else
              blocks=entry['words']
              raise '证词记录无效' unless blocks.is_a?(Array) && !blocks.empty? && blocks.all? do |place,rows|
                place.is_a?(String) && rows.is_a?(Array) && !rows.empty? &&
                  rows.all? { |k,t| k.is_a?(String) && Stories.who(k.to_sym) && t.is_a?(String) }
              end
            end
          end
        end
      end
      def endings; album.fetch('ends'); end
      def pending; album.fetch('pending'); end
      def testimony
        y=record.merge(endings.transform_values { |e| e['pick'] })
        y.merge(Memory.recognition(y))
      end
      def missing(reel)
        all=record.merge(endings)
        all['films']=1 if Stories::TABS[1].all? { |s| endings.key?(s.key) }
        reel.need.reject { |q| Stories.match?(q,all) }
      end
      # Repeat visits may add testimony. Replays use the first visit's actual
      # text. Saves predating this feature have no supplemental testimony.
      def added_testimony(key,replay=false)
        first=album['quotes']
        return first.fetch(key.to_s,[]).map { |who,t| [who.to_sym,t] } if replay
        out=[]
        if key==:music_after && endings.key?('postmarks')
          out<<[:ning,'你妈妈托我捎张明信片。小智画的，这回记得在背面写门牌号了。']
        end
        if key==:altar_after && endings.key?('twin')
          out<<[:aspect,'上回吾准两个真新镇在此停靠。林渡，汝是回来探望旧客，还是又有人未归？']
          out<<[:aspect,'小智只肯借吾一半伞。另一半，留给后来的人。'] if endings.key?('umbrella')
        elsif [:years,:ages].include?(key) && endings.key?('fold')
          out<<[:-,'时拉比把信角再折一遍。你一下懂了。这是它和雪成留给你的暗号。']
        elsif key==:wings && endings.key?('water')
          out<<[:-,'你向风脊的守望者提起了水都的另一只拉帝亚斯。它想知道，救护站收不收山上的伤员。']
        elsif [:porter,:report0,:report1].include?(key) && endings.key?('twin')
          out<<[:guard,'刚才那个戴帽子的小伙落下两张票。你看，这回连票夹都分左右两格了。']
        elsif key==:music_after && endings.key?('rest')
          out<<[:ning,'竹兰寄来一卷空白带。你妈妈在上面录了四个字。下次来坐。']
        end
        first[key.to_s] ||= out.map { |k,t| [k.to_s,t] } unless done?(key) || out.empty?
        out
      end
    end
  end
end
