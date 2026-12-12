# Each reel is a small stage play. One choice per reel, stable keys for saves.
# ^ changes scene and viewpoint. > adds a playable cue followed by dialogue.
module Azure
  module City
    module Stories
      PEOPLE={
        ash:'小智',brock:'小刚',misty:'小霞',red:'赤红',dawn:'小光',serena:'莎莉娜',
        oak:'大木博士',delia:'花子',jessie:'武藏',james:'小次郎',boss:'坂木',game_boss:'坂木 · 常青旧馆主',game_oak:'大木博士 · 游戏关都',cynthia:'竹兰',
        blue:'青绿',lance:'阿渡',may:'小遥',sam:'雪成',
        alt:'小智 · 另一段旅程',father:'武能',boy:'男孩',molly:'小美',max:'小胜',
        koko:'可可',aaron:'亚朗',lin:'林渡',copy:'另一只喵喵',masked:'蒙面旅客',sil:'剪影'
      }
      MON={
        'onix'=>['大岩蛇',:rock],'spearow'=>['烈雀',:normal],'gyarados'=>['暴鲤龙',:water],
        'corsola'=>['太阳珊瑚',:water],'tentacruel'=>['毒刺水母',:water],
        'charizard'=>['喷火龙',:fire],'blastoise'=>['水箭龟',:water],'venusaur'=>['妙蛙花',:grass],
        'pidgeot'=>['大比鸟',:normal],'alakazam'=>['胡地',:psychic],'rhydon'=>['钻角犀兽',:rock],
        'arcanine'=>['风速狗',:fire],'exeggutor'=>['椰蛋树',:grass],
        'mesprit'=>['艾姆利多',:psychic],'piplup'=>['波加曼',:water],'ariados'=>['阿利多斯',:dark],
        'fennekin'=>['火狐狸',:fire],'braixen'=>['长尾火狐',:fire],'combusken'=>['力壮鸡',:fire],
        "charmeleon"=>["火恐龙",:fire],
        "torchic"=>["火稚鸡",:fire],
        'mudkip'=>['水跃鱼',:water],'sudowoodo'=>['树才怪',:rock],
        'hooh'=>['凤王',:fire],'mewtwo'=>['超梦',:psychic],'lugia'=>['洛奇亚',:psychic],
        'entei'=>['炎帝',:fire],'unown'=>['未知图腾',:psychic],'meowth'=>['喵喵',:normal],
        'latios'=>['拉帝欧斯',:psychic],'jirachi'=>['基拉祈',:psychic],
        'deoxys'=>['代欧奇希斯',:psychic],'rayquaza'=>['烈空坐',:normal],
        'manaphy'=>['玛纳霏',:water],'darkrai'=>['达克莱伊',:dark],
        'dialga'=>['帝牙卢卡',:rock],'palkia'=>['帕路奇亚',:water],
        'shaymin'=>['谢米',:grass],'giratina'=>['骑拉帝纳',:dark],'arceus'=>['阿尔宙斯',:normal],
        'zoroark'=>['索罗亚克',:dark],'victini'=>['比克提尼',:fire],
        'zekrom'=>['捷克罗姆',:electric],'reshiram'=>['莱希拉姆',:fire],
        'keldeo'=>['凯路迪欧',:water],'kyurem'=>['酋雷姆',:ice],
        'genesect'=>['盖诺赛克特',:electric],'diancie'=>['蒂安希',:rock],
        'yveltal'=>['伊裴尔塔尔',:dark],'xerneas'=>['哲尔尼亚斯',:grass],
        'hoopa'=>['胡帕',:psychic],'magearna'=>['玛机雅娜',:psychic],'volcanion'=>['波尔凯尼恩',:fire],
        'marshadow'=>['玛夏多',:dark],'zeraora'=>['捷拉奥拉',:electric],
        'zarude'=>['萨戮德 · 阿爸',:grass],'magnemite'=>['小磁怪',:electric],
        'porygon2'=>['多边兽Ⅱ',:normal],'porygonz'=>['多边兽Ｚ',:normal],
        'crobat'=>['叉字蝠',:dark],'staryu'=>['海星星',:water],'psyduck'=>['可达鸭',:water],
        'wobbuffet'=>['果然翁',:psychic],'mrmime'=>['魔墙人偶',:psychic],
        'dragonite'=>['快龙',:normal],'garchomp'=>['烈咬陆鲨',:rock],'persian'=>['猫老大',:normal],
        'arbok'=>['阿柏怪',:dark],'beedrill'=>['大针蜂',:normal],
        'poochyena'=>['土狼犬',:dark],'ponyta'=>['小火马',:fire]
      }.merge(SPECIES)
      STARTERS=%w[charizard venusaur blastoise]
      RIVALS=%w[arcanine+exeggutor+blastoise exeggutor+gyarados+charizard gyarados+arcanine+venusaur]
      Script=Struct.new(:key,:tab,:title,:hook,:star,:need,:cues) do
        def year
          key.sub('b',' 黑').sub('w',' 白') if tab==1
        end
      end
      Cue=Struct.new(:role,:pet,:z,:spawn,:place,:spot,:npc,:action,:goal,:lines,:options)
      def self.who(id)
        PEOPLE[id] || (CAST[id] || MON.fetch(id.to_s)).first
      end
      def self.parse(file,tab)
        out=[]
        cue=reel=stage=nil
        File.foreach(File.join(__dir__,file+'.txt'),encoding:'UTF-8') do |row|
          row=row.strip
          next if row.empty? || row.start_with?('#')
          head,tail=row.split(' ',2)
          case head
          when '='
            key,title,hook,star,needs=tail.split('|')
            reel=Script.new(key,tab,title,hook,star,needs.to_s.split('+'),[])
            out<<reel
            cue=stage=nil
          when '^'
            who,pet,pos,label=tail.split(' ',4)
            z,x,y=pos.split(',').map { |v| Integer(v) }
            stage=[who.to_sym,pet,z,City.position(z,x,y),label]
          when '>'
            pos,npc,action,goal=tail.split(' ',4)
            xy=pos=='-' ? nil : City.position(stage[2],*pos.split(',').map { |v| Integer(v) })
            cue=Cue.new(*stage,xy,npc.to_sym,action,goal,[],[])
            stage[3]=nil
            reel.cues<<cue
          when '?'
            cue.options=tail.split('|')
          else
            who,gate=head.split('@',2)
            cue.lines<<[who.to_sym,tail,gate]
          end
        end
        out
      end
      TABS=%w[people seasons inquiries].each_with_index.map { |f,i| parse(f,i) }
      TABS[2].concat(parse('return_line',2))
      ALL=TABS.flatten.map { |s| [s.key,s] }.to_h
      def self.match?(gate,context)
        return true unless gate
        gate.split('/').any? do |item|
          negative=item.start_with?('!')
          key,n=item.delete_prefix('!').split('=')
          yes=context.key?(key) && (!n || context[key]==n.to_i)
          negative ? !yes : yes
        end
      end
      def self.need_label(token)
        token.split('/').map do |k|
          next '剧场 24 篇' if k=='films'
          next '零号站台 · 送还车票' if k=='home'
          next '泉州 · 回家吃面' if k=='supper'
          s=ALL.fetch(k)
          s.year || (s.tab==0 ? who(s.cues.first.role) : s.title)
        end.join(' 或 ')
      end
    end
  end
end
