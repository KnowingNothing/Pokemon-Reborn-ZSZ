module Azure
  class Canvas
    BINDING=0x101b30
    def book_backdrop(script)
      art=paper(script ? script.cues.first.z : 23)
      put(art,720,448,1482,988,1)
      box(0,0,W,H,BINDING,2,167)
      mark(:shade,410,H/2,845,H,BINDING,4,162)
      box(698,0,742,H,BINDING,3,225)
      box(698,32,1,800,EDGE,4)
      mark(:gem,698,110,24,24,GOLD,5)
      panel(1315,38,83,45,BINDING,button(:back,1315,38,83,45) ? GOLD : EDGE,6)
      label(1356,60,'返 回',18,MUTE,:center,8)
    end
    def new_book?(s)
      t=@scene.new_reels
      t && t.first==@g && t[1].include?(s.key)
    end
    def book_plate(s)
      x=349
      tab=s.tab
      vol=@scene.volume
      label(57,59,'旅 人 列 传',26,WHITE,:left,10,true)
      label(639,59,'归  航    /    两个真新镇',19,GOLD,:right,10)
      box(58,98,584,1,EDGE,8)
      hero=s.cues.first.role
      name=Books.who(hero)
      lead=s.year || ['个人列传',nil,'现在线'][tab]
      lead="第 #{@g.endings.keys.index(s.key)+1} 份证词" if vol==3
      label(x,141,"#{lead}     ·     #{name}",23,GOLD,:center,10,true)
      label(x,204,s.title,s.title.size>12 ? 35 : 44,WHITE,:center,10,true,true)
      # The circle is a full-height seal. The hero and patron cast different shadows.
      mark(:glow,402,394,594,385,0x5ecdd8,7,156,0,true)
      mark(:ring,380,399,278,278,GOLD,8,132)
      mark(:compass,380,399,306,306,GOLD,8,52,-@clock*1.7)
      mark(:disc,240,509,172,35,INK,8,149)
      mon_art(s.star,417,397+Math.sin(@clock*1.8)*4,319,10)
      person(hero,226,513,197,11)
      label(349,570,Books.who(s.star.to_sym),18,GOLD,:center,12,true,true)
      rows(s.hook,26).each_with_index { |t,i| label(x,618+i*31,t,22,WHITE,:center,10,false,true) }
      saved=@g.pending[s.key]
      endnote=@g.endings[s.key]
      missing=@g.missing(s).map { |t| Books.need_label(t) }
      if vol==3
        desc='只记录第一次经历的对白与选择'
        enter='阅读原话'
      elsif saved
        desc="已暂存    #{saved['act']+1}  /  #{s.cues.size}    ·    #{s.cues[saved['act']].place}"
        enter='继续这一篇'
      elsif endnote
        desc='初次证词已封存。重玩可尝试别的选择。'
        enter='重新经历'
      elsif missing.empty?
        desc=([ '往昔','往昔 · 同人短篇','联合调查' ][tab])+"    /    #{s.cues.size} 幕    /    随时可暂存"
        enter=tab==2 ? '开始调查' : '进入回忆'
      else
        desc='还需    '+missing.join('   ·   ')
        enter='查找上一条线索'
      end
      label(x,710,desc,19,missing.empty? ? AQUA : GOLD,:center,13,true,true)
      has_thread=Books.thread(s)
      a=has_thread ? 66 : 180
      hot=button(:start_reel,a,754,338,62)
      panel(a,754,338,62,hot ? WHITE : GOLD,GOLD,11,255,12)
      label(a+169,785,"F    #{enter}",23,BINDING,:center,14,true)
      if has_thread
        hot=button(:threads,420,754,211,62)
        panel(420,754,211,62,BINDING,hot ? GOLD : EDGE,11,250,12)
        label(525,785,'I    对照线索',22,AQUA,:center,14,true)
      end
    end
    def books
      scene=@scene
      vol=scene.volume
      collection=scene.books
      s=scene.book
      z=15
      book_backdrop(s)
      %w[人物 剧场 追问 证词].each_with_index do |name,i|
        x=755+i*136
        hot=button([:tab,i],x,27,112,76)
        color=vol==i ? GOLD : (hot ? WHITE : MUTE)
        label(x+56,59,name,24,color,:center,z,true)
        box(x,98,112,vol==i ? 3 : 1,vol==i ? GOLD : EDGE,z)
        mark(:disc,x+94,44,8,8,AQUA,z) if i==2 && Books::TABS[2].any? { |a| new_book?(a) }
      end
      unless s
        label(1040,388,'完成一篇后，就能回看当时听到的原话。',22,WHITE,:center,20)
        label(1040,440,'← →   切换到其他卷',20,GOLD,:center,20)
        return
      end
      book_plate(s)
      k=scene.index/6
      done=collection.count { |a| @g.endings.key?(a.key) }
      msg=['从他们的眼睛看出去','依日本首映年份排列','从一件反常的小事追起','初次完成的记录   ·   最近的在前'][vol]
      t=scene.new_reels
      if t && t.first==@g && !t[1].empty?
        msg='新追问   ·   '+Books::ALL[t[1].first].title+(t[1].size>1 ? " 等 #{t[1].size} 篇" : '')
        button([:tab,2],746,106,505,59)
      end
      label(754,131,msg,19,AQUA,:left,z)
      label(1373,131,"#{done}  /  #{collection.length}",18,MUTE,:right,z)
      collection[k*6,6].each_with_index do |r,j|
        y=166+91*j
        a=k*6+j
        sel=scene.index==a
        active=@g.missing(r).empty?
        hot=button([:entry,a],744,y,637,80)
        fill=sel ? 0x23405a : 0x1b3046
        panel(744,y,637,80,fill,sel ? GOLD : hot ? MUTE : fill,z,245,13)
        col=sel ? GOLD : (active ? WHITE : MUTE)
        if vol==0
          person(r.cues.first.role,788,y+69,66,z+1)
          left=Books.who(r.cues.first.role)
        else
          mon_art(r.star,789,y+40,68,z+1)
          left=r.year || (vol==3 ? Books.who(r.cues.first.role) : format('%02d',a+1))
        end
        label(835,y+40,left,20,col,:left,z+2,true)
        label(946,y+40,r.title,r.title.length>14 ? 19 : 23,col,:left,z+2,sel)
        stamp=vol==3 ? '原话' : @g.pending.key?(r.key) ? '继续' : @g.endings.key?(r.key) ? '已录' :
          new_book?(r) ? '新' : active ? '可读' : '待查'
        label(1357,y+40,stamp,17,active ? AQUA : MUTE,:right,z+3)
      end
      folio(k,(collection.size+5)/6,1063,749)
      label(1063,812,'← → 切卷      ↑ ↓ 选篇      Q E 翻页      F 进入',18,MUTE,:center,22)
    end
    def folio(k,n,x,y)
      button(:prev_page,x-174,y-26,102,52)
      button(:next_page,x+72,y-26,102,52)
      label(x,y,"上一页         #{k+1}   /   #{n}         下一页",20,GOLD,:center,20)
    end
    def threads
      node=Books::ALL.fetch(@scene.thread)
      b=paper(node.cues.first.z)
      put(b,W/2,H/2,W,960,1)
      box(0,0,W,H,BINDING,2,212)
      label(88,69,'线 索 对 照',24,GOLD,:left,7,true)
      label(1337,69,'Esc   返回书架',20,WHITE,:right,8)
      button(:back,1158,33,204,68)
      box(88,118,1264,1,EDGE,6)
      mark(:glow,296,398,516,478,AQUA,6,128,0,true)
      mark(:ring,295,383,305,305,GOLD,7,150)
      mon_art(node.star,295,395,306,8)
      label(292,185,node.title,33,WHITE,:center,7,true)
      rows(node.hook,18).each_with_index { |t,k| label(291,602+35*k,t,21,WHITE,:center,8) }
      panel(108,732,365,59,button(:inquire,108,732,365,59) ? WHITE : GOLD,GOLD,7,255,13)
      label(290,761,'F    查看这条追问',22,BINDING,:center,8,true)
      links=Books::THREADS.fetch(node.key)
      box(550,213,2,158*(links.size-1),GOLD,6)
      links.each_with_index do |(key,part),i|
        ref=Books::ALL.fetch(key)
        quote=Books.quote(@g,key,part)
        y=153+i*158
        hot=button([:quote,key],578,y,772,145)
        col=quote ? AQUA : MUTE
        mark(:disc,551,y+61,31,31,BINDING,7)
        mark(quote ? :gem : :ring,551,y+61,20,20,col,9)
        panel(578,y,772,145,0x152840,hot ? GOLD : (quote ? EDGE : 0x2c4357),7,252)
        title=(ref.year || ['人物','剧场','追问'][ref.tab])+'   /   '+ref.title
        label(607,y+30,title,20,col,:left,10,true)
        if quote
          who,line,place=quote
          speaker=who==:- ? '见闻' : Books.who(who)
          label(1320,y+30,speaker+'   ·   第 '+(@g.endings.keys.index(key)+1).to_s+' 份',18,GOLD,:right,10)
          rows(line,34).each_with_index { |t,j| label(608,y+70+j*27,t,20,WHITE,:left,10) }
        else
          label(608,y+80,'尚缺证词     ·     点此查看章节',20,MUTE,:left,10)
        end
      end
      label(582,809,'记下的是第一次听见的原话。点任意一页可回到那一篇。',19,MUTE,:left,10)
    end
    def first_testimony
      s=@scene.book
      box(0,0,W,H,BINDING,2)
      b=paper(s.cues.first.z)
      put(b,215,432,400,828,3,[b.width/2-b.height/4,0,b.height/2,b.height])
      box(15,18,400,828,BINDING,4,166)
      mon_art(s.star,215,361,349,7)
      person(s.cues.first.role,218,614,178,8)
      rows(s.title,10).each_with_index { |line,k| label(215,697+k*45,line,31,WHITE,:center,9,true,true) }
      label(215,86,'旅 人 证 词',29,GOLD,:center,10,true)
      label(466,60,"原话    ·    第 #{@g.endings.keys.index(s.key)+1} 份    /    首次经历",22,GOLD,:left,8,true)
      button(:back,1199,27,168,72)
      label(1356,62,'Esc   返回书架',20,MUTE,:right,9)
      k=@scene.leaf
      @scene.readout[k*5,5].each_with_index do |(place,id,txt,first),j|
        y=102+131*j
        box(466,y,891,1,EDGE,6)
        label(467,y+25,id==:- ? '见闻' : Books.who(id),19,AQUA,:left,8,true)
        label(1357,y+25,place,17,MUTE,:right,8) if first || j==0
        rows(txt,39).each_with_index { |v,i| label(466,y+60+28*i,v,21,WHITE,:left,8) }
      end
      folio(k,(@scene.readout.length+4)/5,927,801)
    end
  end
end
