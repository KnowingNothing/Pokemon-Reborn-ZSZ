module Azure
  class Scene
    attr_reader :volume,:leaf,:readout,:new_reels
    def reel?; game.is_a?(City::Reel); end
    def shelf(tab=nil,n=nil)
      if reel?
        reel=game.script
        persist
        @game=game.owner
        tab=reel.tab; n=City::Stories::TABS[tab].index(reel)
      end
      if game.battle? || game.battle_key || game.event
        game.say('先完成这场交战或对话，再打开旅人列传。',2.5)
        return resume
      end
      @positions ||= {}
      @positions[@slot] ||= [0,0,0,0,2]
      pos=@positions[@slot]
      tab ||= pos[4]
      pos[4]=@volume=tab
      @replay=nil
      menu(:shelf,(n || pos[tab]).clamp(0,[books.length-1,0].max))
      pos[tab]=index
    end
    def books
      return City::Stories::TABS[volume] unless volume==3
      game.endings.keys.reverse.map { |id| City::Stories::ALL[id] }
    end
    def book; books[index]; end
    attr_reader :thread
    def shelf_input(back,enter,dx,dy)
      if mode==:threads
        return shelf if back || tap(:C) || tap(:I)
        target=@click && @click.is_a?(Array) && @click.first==:quote && @click.last
        target=thread if enter || tap(:F) || @click==:inquire
        if target
          s=City::Stories::ALL.fetch(target)
          shelf(s.tab,City::Stories::TABS[s.tab].index(s))
        end
        return
      end
      if mode==:readout
        return shelf if back || tap(:C) || tap(:N)
        delta=dx+dy
        delta=1 if enter || tap(:F) || @click==:next_page
        delta=-1 if @click==:prev_page
        @leaf=(@leaf+delta).clamp(0,(readout.size-1)/5)
        return
      end
      return resume if back || tap(:C)
      if dx!=0 || tap(:TAB)
        return shelf((volume+(dx==0 ? 1 : dx))%4)
      end
      if @click.is_a?(Array)
        key,n=@click
        return shelf(n) if key==:tab
        return shelf(volume,n) if key==:entry && n!=index
        enter=true if key==:entry
      end
      return if books.empty?
      if tap(:I) || @click==:threads
        @thread=City::Stories.thread(book)
        return menu(:threads,index) if thread
      end
      nextpage=@click==:next_page || tap(:E)
      if nextpage || @click==:prev_page || tap(:Q)
        return shelf(volume,6*((index/6+(nextpage ? 1 : -1))%((books.size+5)/6)))
      end
      return shelf(volume,(index+dy)%books.length) if dy!=0
      return unless enter || tap(:F) || @click==:start_reel
      if volume==3
        @leaf=0
        @readout=game.endings.fetch(book.key).fetch('words').flat_map do |place,lines|
          lines.each_with_index.map { |(id,s),j| [place,id.to_sym,s,j==0] }
        end
        menu(:readout,index)
      elsif (needs=game.missing(book)).any?
        first=needs.first.split('/').first
        return resume if first=='home'
        return open_world(:homeport) if first=='supper'
        first=City::Stories::TABS[1].find { |s| !game.endings.key?(s.key) }.key if first=='films'
        s=City::Stories::ALL[first]
        shelf(s.tab,City::Stories::TABS[s.tab].index(s))
      else
        @new_reels=nil
        game.album['itinerary']=book.key if %w[return_rift return_train].include?(book.key)
        @game=City::Reel.new(game,book.key,@power)
        resume
      end
    end
    def chapter_commit(pick)
      before=City::Stories::TABS[2].reject { |s| game.owner.missing(s).empty? }
      game.complete(pick)
      if game.finished && %w[return_rift return_train].include?(game.script.key)
        trip=game.script.key
        @game=game.owner
        game.album.delete('itinerary')
        game.album['itinerary']='return_train' if trip=='return_rift'
        game.say('归航回执单已收入背包。',5) if trip=='return_train'
        return resume
      end
      if game.finished
        list=before.select { |s| game.owner.missing(s).empty? }.map(&:key)
        @new_reels=[game.owner,list,game.script.key]
        shelf
      else
        resume
      end
    end
    def chapter_play(dt)
      return menu(:party,game.roster.keys.index(game.pet.id)) if game.itinerary? && tap(:P)
      if game.dual_plane? && (tap(:C) || @click==:plane)
        game.turn_plane
        persist
        return
      end
      if game.itinerary? && (tap(:ESCAPE) || @click==:pause)
        persist
        @game=game.owner
        game.album.delete('itinerary')
        return resume
      end
      return shelf if tap(:ESCAPE) || tap(:C) || @click==:pause
      game.walk_to(*game.waypoint) if (@click==:cue || tap(:H)) && game.waypoint
      if game.station && game.kind=='song'
        i=[:J,:K,:L].index { |k| tap(k) }
        i=@click if @click.is_a?(Integer)
        if i
          play_note("note#{i}")
          game.rhythm(i)
        end
      end
      field_input(dt)
    end
  end
end
