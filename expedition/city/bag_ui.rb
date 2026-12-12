module Azure
  class Scene
    attr_reader :bag_tab,:ceremony
    def open_bag(tab=0,index=0)
      @bag_tab=tab
      menu(:bag,index)
    end
    def bag_entries
      City::Satchel::ITEMS.keys.select { |id| City::Satchel::ITEMS[id][0]==bag_tab && game.count_item(id)>0 }
    end
    def bag_input(back,enter,dx,dy)
      return resume if back || tap(:B)
      return open_bag((bag_tab+dx)%4) if dx!=0
      if @click.is_a?(Array)
        return open_bag(@click.last) if @click.first==:bag_tab
        @index=@click.last if @click.first==:bag_row
      end
      entries=bag_entries
      return if entries.empty?
      @index=(index+dy)%entries.length
      return unless enter || tap(:F) || @click==:use_item
      id=entries[index]
      if bag_tab<=1
        game.bind_item(id)
      elsif id=='scarf'
        game.pack['wear_scarf']=!game.scarf?
      elsif City::Satchel::WEAR.include?(id)
        game.equip_item(game.pet.id,id)
      elsif City::Satchel::STONES.value?(id)
        target=game.bag.keys.find { |k| game.evolution_options(k).any? { |o| City::Satchel::STONES[o[3]]==id } }
        if target
          @subject=target;@evolution_from=:bag
          return menu(:evolution,game.evolution_options(target).index { |o| City::Satchel::STONES[o[3]]==id })
        end
      end
      @index=[index,[bag_entries.size-1,0].max].min
      persist
    end
  end
  class Canvas
    def pixel_ball(x,y,size,z,color=0xc95048,roll=0)
      # Pixel coordinates refer to a 16 by 16 drawing, pivoted at its centre.
      [[-5,-7,10,1],[-7,-6,14,12],[-6,6,12,1],[-4,7,8,1]].each do |l,t,w,h|
        box(x+l*size/16.0,y+t*size/16.0,w*size/16.0,h*size/16.0,NIGHT_INK,z)
      end
      [[-4,-6,8,1],[-6,-5,12,4],[-6,1,12,4],[-4,5,8,1],[-2,-2,4,4]].each_with_index do |(l,t,w,h),i|
        box(x+l*size/16.0+roll,y+t*size/16.0,w*size/16.0,h*size/16.0,i<2 ? color : PAPER,z+1)
      end
    end
    def clue_item(id,x,y,size,z)
      if City::Satchel::ITEMS[id][0]==3
        fitted(art_file('keepsakes/'+id),x,y,size*1.42,size*1.42,z)
      elsif City::Satchel::ITEMS[id][0]==1
        pixel_ball(x,y,size,z,{'ball'=>0xd85049,'great'=>0x4579b6,'ultra'=>0xb59742,'dusk'=>0x49856c}.fetch(id))
      elsif City::Satchel::ITEMS[id][0]==0
        panel(x-35,y-34,70,88,0xb5d7ce,NIGHT_INK,z,255,7);box(x-15,y-54,30,23,0xd6a47e,z+1)
        box(x-16,y+5,32,9,PAPER,z+3);box(x-4,y-7,9,32,PAPER,z+3)
      else
        c={'fire'=>0xe18a68,'thunder'=>GOLD,'water'=>0x7abade,'charcoal'=>0x785c64,'drop'=>0x75c7dd,'seed'=>0x86bd76}.fetch(id,GOLD)
        mark(:gem,x,y,size*0.8,size,c,z);mark(:shine,x-13,y-13,32,32,PAPER,z+2)
      end
    end
    def bag_panel
      items=City::Satchel::ITEMS;tab=@scene.bag_tab
      panel(88,62,1264,730,PAPER,NIGHT_INK,MENU,255,10)
      label(129,113,'旅行背包',39,NIGHT_INK,:left,MENU+5,true)
      City::Satchel::TABS.each_with_index do |name,i|
        x=128+i*301
        panel(x,159,282,54,i==tab ? 0x315963 : 0xdfd6c0,NIGHT_INK,MENU+4,255,5)
        label(x+141,186,name,23,i==tab ? PAPER : NIGHT_INK,:center,MENU+7,true)
        button([:bag_tab,i],x,159,282,54)
      end
      entries=@scene.bag_entries;id=entries[@scene.index]
      entries.each_with_index do |key,i|
        y=246+i*44;current=i==@scene.index
        box(128,y,532,39,current ? 0xe7c891 : 0xf1e5cd,MENU+3)
        label(145,y+19,items[key][1],22,NIGHT_INK,:left,MENU+6,current)
        label(639,y+19,"×#{@g.count_item(key)}",19,NIGHT_INK,:right,MENU+6)
        button([:bag_row,i],128,y,532,39)
      end
      label(146,285,'这一袋还空着。',22,0x6b6863,:left,MENU+7) if entries.empty?
      if id
        clue_item(id,1010,347,134,MENU+5)
        label(1010,472,items[id][1],29,NIGHT_INK,:center,MENU+8,true)
        rows(items[id][2],21).each_with_index { |line,i| label(751,524+i*32,line,22,NIGHT_INK,:left,MENU+9) }
        desc=case tab
        when 0,1 then id=='revive' ? '倒下时自动使用' : (@g.quick_item(tab)==id ? "已绑定 #{tab==0 ? 'Q' : 'E'}" : 'F　绑定快捷键')
        when 2 then id=='scarf' ? (@g.scarf? ? 'F　卸下围巾' : 'F　装备围巾') : 'F　使用或交给当前伙伴'
        when 3 then '随身证物'
        end
        panel(815,627,396,51,0x315963,NIGHT_INK,MENU+4,255,5)
        label(1013,651,desc,20,PAPER,:center,MENU+8,true)
        button(:use_item,815,627,396,51)
      end
      label(129,740,'← →　分类　　 ↑ ↓　选择　　 B / Esc　收起',18,0x685e59,:left,MENU+8)
    end
    def evolution_film
      from,to,start=@scene.ceremony;t=@clock-start
      box(0,0,W,H,0x142342,MENU)
      52.times do |i|
        u=(i*311+73)%W;v=(i*193+83)%H
        mark(:spark,u,v,3+i%5,4+i%9,0xc4dafa,MENU+1,120+90*Math.sin(t*2+i))
      end
      key=t<2.7 && (t*3+t*t*2).to_i.even? ? from : to
      spr=cut_figure(key,W/2,543,224+14*Math.sin(t*3),0.14,:idle,(t*0.7)%1,[2,4,12],MENU+4)
      spr.color.set(255,255,255,225*(Math.sin(t*(4+t*3))**2)) if spr && t<2.8
      if t>2.55 && t<3.15
        box(0,0,W,H,PAPER,MENU+8,225*[1-(t-2.7).abs/0.45,0].max)
      end
      if t>=2.85
        label(W/2,655,"恭喜！你的#{SPECIES[from][0]}进化成了#{SPECIES[to][0]}！",34,PAPER,:center,MENU+12,true)
        label(W/2,716,"学会了#{@g.move_for(to,0)[1]}！",23,GOLD,:center,MENU+12) if @g.move_for(to,0)!=@g.move_for(from,0)
      end
    end
  end
end
