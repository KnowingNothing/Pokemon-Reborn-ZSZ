module Azure
  module City
    # Physical ports use WGS84 longitude and latitude, without political borders.
    # Reborn marks a fictional opening, not a landmass in the Pacific.
    Port=Struct.new(:key,:name,:x,:y,:unlock,:hint,:news,:scene,:layer) do
      def uv
        layer==:sky ? [x/780.0,y/439.0] : [((x+26)%360)/360.0,(90-y)/180.0]
      end
      def km(other)
        return unless layer==:earth && other.layer==:earth
        k=Math::PI/180
        h=Math.sin((y-other.y)*k/2)**2+Math.cos(y*k)*Math.cos(other.y*k)*Math.sin((x-other.x)*k/2)**2
        (12742*Math.asin(Math.sqrt(h.clamp(0.0,1.0)))).round
      end
    end
    PORTS={}
    [
      [:reborn,'重生市',168,32,nil,nil,'太平洋上的入口通向另一片大陆。沿海铁路和第一班夜车都在对岸。',0],
      [:homeport,'中国 · 泉州',118.68,24.91,:crash,nil,'妈妈的家书。小舟说是到家了，饭桌上还是少一个人。回潮往返，城里只过一瞬。',17],
      [:otaru,'日本 · 小樽',141,43,:parcel,'在刺桐渡找一封没上船的信。','「你们寄来的空箱子里，我取出二十四支药。」星野澪来信。'],
      [:desert,'中国 · 敦煌',94.7,40,:archive,'查看训练家学校的旧线档案。','旧线向西，止于一座只在风停时打开的驿站。'],
      [:tide,'印度 · 科钦',76,10,:ferryman,'听潮汐岛洞口的回音。','渔民拉起一面网。网里裹着来自珊瑚港的半截路牌。'],
      [:light,'印度尼西亚 · 泗水',113,-7,:volt,'先去赢一枚伏特徽章。','电系馆主协会收到一份停电记录。两座港城在同一秒恢复了供电。'],
      [:archive,'埃及 · 亚历山大',30,31,:archive_mail,'一卷原声或一盘旧底带能让此地回信。','修复师萨米尔问，隔了半个地球，两截磁带怎么会接得上？'],
      [:names,'智利 · 瓦尔帕莱索',-71.6,-33,:name_mail,'为门后的声音取名，或去雪峰上结识风的主人。','「第七部缆车多报了一位乘客。今天它自己起了名字。」瓦伦蒂娜来信。'],
      [:fjord,'挪威 · 特罗姆瑟',19,70,:wings,'去风脊听风铃。','飞行队画出一条沿极光迁徙的路线。终点的机场早已废弃。'],
      [:trunk,'巴西 · 马瑙斯',-60,-3,:uplink,'找到黑曜石公园灾变的源头。','两条颜色不同的河上出现了同一片树荫。'],
      [:wa,'肯尼亚 · 拉穆',41,-2,:home,'完成零号站台救援。','「能否寄来一本没写过名字的名册？」渡口下锚了一条新船。'],
      [:water,'意大利 · 威尼斯',12,45,:shoal,'寻找一条游不过桥的鱼。','潟湖里的宝可梦失去了回游的支流。'],
      [:busan,'韩国 · 釜山',129,35],[:steppe,'蒙古国 · 乌兰巴托',107,48],
      [:kazan,'俄罗斯 · 喀山',49,56],[:yakut,'俄罗斯 · 雅库茨克',130,62],
      [:muscat,'阿曼 · 马斯喀特',59,23],[:eire,'爱尔兰 · 科克',-8,52],
      [:morocco,'摩洛哥 · 非斯',-5,34],[:cape,'南非 · 开普敦',18,-34],
      [:benin,'贝宁 · 科托努',2,6],[:au,'澳大利亚 · 霍巴特',147,-43],
      [:nz,'新西兰 · 惠灵顿',175,-41],[:fiji,'斐济 · 苏瓦',178,-18],
      [:honolulu,'美国 · 檀香山',-158,21],[:canada,'加拿大 · 温哥华',-123,49],
      [:halifax,'加拿大 · 哈利法克斯',-64,45],[:us,'美国 · 新奥尔良',-90,30],
      [:mexico,'墨西哥 · 瓦哈卡',-97,17],[:peru,'秘鲁 · 库斯科',-72,-14],
      [:patagonia,'阿根廷 · 乌斯怀亚',-68,-55],[:south,'南极 · 罗斯海',-169,-72]
    ].each do |row|
      obj=Port.new(*row)
      obj.layer=:earth
      PORTS[obj.key]=obj.freeze
    end
    [
      [:origin,'阿尔宙斯 · 始源之殿',394,140,:banyan,'在泉州寻找树根长在天上的地方。','那里每一扇门都曾是某人回家的路。现在只开放外庭。',18],
      [:time,'帝牙卢卡 · 未刻钟堂',159,48,:amber,'寻找外庭西侧的琥珀。','钟面每天伸出一刻，等一个最后也没能出发的人。'],
      [:space,'帕路奇亚 · 万门殿',642,52,:stranger,'爬上外庭东侧多出来的一阶。','两张病床之间只剩一步。两颗星球上的人正在争论谁能走过来。'],
      [:reverse,'骑拉帝纳 · 倒悬之殿',392,325,:hinge,'在日月相重的地方留下两个脚印。','每一段被省去的路，都落在背面。'],
      [:seasons,'时拉比 · 静秒庭院',91,166,:ages,'森林里有一道停了很久的门。','一班夜车正穿过四个不同的季节。',15],
      [:storm,'烈空坐 · 息风廊',699,176,:wings,'结识风铃召来的那位旅客。','它听见了两个世界抢同一口气的声音。'],
      [:ocean,'盖欧卡 · 还潮殿',112,350,:ferryman,'聆听领航者的歌。','一滴水里有一条鲤鱼王走完一生的海路。'],
      [:mantle,'固拉多 · 熔脊殿',233,245],[:night,'露奈雅拉 · 背月宫',547,257],
      [:crystal,'奈克洛兹玛 · 无灯城',643,355]
    ].each do |row|
      obj=Port.new(*row)
      obj.layer=:sky
      PORTS[obj.key]=obj.freeze
    end
    PORTS.freeze
    LAYERS=PORTS.values.group_by(&:layer)

    class Run
      def local_port
        {17=>:homeport,18=>:origin,15=>:seasons}.fetch(zone,:reborn)
      end
      def port_found?(port)
        return true if port.scene && beacons.include?(port.scene)
        case port.unlock
        when :archive_mail then done?(:reel) || (done?(:supper) && record['verdict']==0)
        when :name_mail then done?(:wings) || (done?(:supper) && record['verdict']==1)
        when :parcel then done?(:parcel) || done?(:supper)
        else port.unlock && done?(port.unlock)
        end
      end
      def visibility(port)
        return :lost unless port_found?(port)
        return :signal unless port.scene
        beacons.include?(port.scene) ? :visited : :open
      end
      def port_action(port)
        return if !port.scene || !port_found?(port) || port.key==local_port
        return if battle? || battle_key || step==:quay || event || notes
        return '返回重生市' if port.key==:reborn
        {homeport:'去泉州',origin:'进入外庭',seasons:'前往庭院'}[port.key]
      end
      def sail(key)
        port=PORTS[key]
        return false unless port && port_action(port)
        saved=@mooring if abroad? && key==:reborn
        @mooring=[hero.x,hero.y] if !abroad? && port.scene>=17
        clear_marker
        if saved && world.walk?(*saved) && ![17,18].include?(City.area(*saved))
          land(City.area(*saved))
          move_party(*saved)
        else
          land(port.scene)
        end
        @mooring=nil unless abroad?
        @saving=true
        true
      end
    end
  end
end
