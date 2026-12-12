module Azure
  class Scene
    attr_reader :entering_home,:game,:clock,:mode,:started,:index,:mouse,:error,:outfit,:model_yaw,:subject

    def initialize
      @world=World.new('Expedition/land/island.json')
      @power=MOVES.values.flatten(1).each_with_object({}) do |(key,_),out|
        data=$cache.moves[key]; out[key]=data.basedamage if data
      end
      @slots={}
      setup_slot(:island, City::IslandRun, @world, 'AzureIsland.json')
      grid=City::Grid.new('Expedition/streets/city.json')
      setup_slot(:city, City::Run, grid, 'RebornAtlas.json','RebornCity.json')
      setup_slot(:city_b, City::Run, City::Grid.new('Expedition/streets/city.json'), 'RebornAtlas-B.json','RebornCity-B.json')
      @city_slot=:city
      choose_slot(@city_slot)
      @clock=@next_save=0.0
      @mouse=[-1,-1]
      menu(:title)
    end
    def menu(mode,index=0)
      @mode=mode; @index=index; @outfit=false
      @model_yaw=0.32 if [:party,:evolution,:ceremony].include?(mode)
    end
    def main
      previous=[$ResizeFactorMul,$ResizeOffsetX,$ResizeOffsetY,Graphics.frame_rate,Graphics.show_cursor]
      $ResizeFactorMul,$ResizeOffsetX,$ResizeOffsetY=100,0,0
      Graphics.resize_screen(DISPLAY_W,DISPLAY_H)
      Graphics.scale=0.78/PIXELS unless Graphics.fullscreen
      Graphics.center
      Graphics.frame_rate=60
      Graphics.show_cursor=true
      System.set_window_title('宝可梦 重生 · 零号站台')
      @canvas=Canvas.new
      @canvas.draw(self)
      Graphics.transition(0)
      @stamp=Process.clock_gettime(Process::CLOCK_MONOTONIC)
      while $scene.equal?(self)
        Graphics.update
        # Keep normal Reborn's turbo / mute shortcuts out of this scene only.
        Input.update_KGC_ScreenCapture
        poll
        dt=elapsed
        @clock+=dt
        control(dt)
        break unless $scene.equal?(self)
        audio
        @canvas.draw(self)
      end
      Graphics.freeze
    ensure
      persist if @playing
      @canvas.dispose if @canvas
      Audio.bgm_stop
      $ResizeFactorMul,$ResizeOffsetX,$ResizeOffsetY,rate,cursor=previous
      # On a window-close SystemExit the SDL event loop has stopped. A
      # resize/center request would spin forever waiting for that loop.
      # Only restore window geometry for the live hand-off to stock Reborn.
      if !$! && $scene && !$scene.equal?(self)
        Graphics.frame_rate=rate
        Graphics.show_cursor=cursor
        System.set_window_title(GAMETITLE)
        pbSetResizeFactor($Settings.screensize)
      end
    end
    def elapsed
      now=Process.clock_gettime(Process::CLOCK_MONOTONIC)
      dt=now-@stamp
      @stamp=now
      dt.clamp(0.001,0.055)
    end
    def poll
      @mouse=Input.mouse_in_window? ? [Input.mouse_x/PIXELS,Input.mouse_y/PIXELS] : [-1,-1]
      @click=nil
      if mouse[0]>=0 && Input.trigger?(Input::MOUSELEFT)
        @click=@canvas.click(*mouse)
        @click=[:walk,@canvas.world_point(*mouse)] if !@click && mode==:play && (game.city? || game.house)
      end
    end
    def tap(key); Input.triggerex?(key); end
    def held(key); Input.pressex?(key); end
    def axis(negative,positive)
      (held(positive) ? 1 : 0)-(held(negative) ? 1 : 0)
    end
    def edge(negative,positive)
      (tap(positive) ? 1 : 0)-(tap(negative) ? 1 : 0)
    end

    def control(dt)
      if tap(:G) || @click==:fullscreen
        Graphics.fullscreen=!Graphics.fullscreen
      end
      if tap(:V) || @click==:contours
        game.contours=!game.contours
        game.say(game.contours ? '已加深人物与伙伴的轮廓。' : '已恢复原画轮廓。',1.6) if mode==:play
        persist if @playing
      end
      if mode==:play
        play(dt)
        return
      end
      back=tap(:ESCAPE) || @click==:back
      enter=tap(:RETURN) || tap(:SPACE)
      dx=edge(:LEFT,:RIGHT)+edge(:A,:D)
      dy=edge(:UP,:DOWN)+edge(:W,:S)
      case mode
      when :title
        @index=(@index+dy)%3
        exit if back
        if (index==0 && dx!=0) || @click==:city_slot
          @city_slot=@city_slot==:city ? :city_b : :city
          choose_slot(@city_slot)
          return menu(:title)
        end
        action=enter ? [:city,:start,:classic][index] : @click
        if action==:classic
          $scene=azure_classic_title
        elsif [:start,:city].include?(action)
          choose_slot(action==:city ? @city_slot : :island)
          @slots[@slot][:started]=@playing=@started=true
          resume
        end
      when :shelf,:readout,:threads
        shelf_input(back,enter,dx,dy)
      when :dialogue
        dialogue_input(back,enter,dx,dy)
      when :journal,:log,:ecology
        journal_input(back,enter,dx,dy)
      when :conch
        if back
          game.note_input(nil)
        else
          n=[:J,:K,:L].index { |key| tap(key) }
          n=@click.last if @click.is_a?(Array) && @click.first==:note
          if n
            play_note("note#{n}")
            game.note_input(n)
            @miss_until=clock+2.0 if game.notes && game.notes.empty?
          end
        end
        resume unless game.notes
      when :bag
        bag_input(back,enter,dx,dy)
      when :ceremony
        if clock-ceremony[2]>=2.8 && !@cried
          @cried=true
          species=ceremony[1].upcase.to_sym
          if game.music
            data=$cache.pkmn[species,0] if $cache.pkmn.key?(species)
            path=format('Audio/SE/%03dCry.ogg',data.dexnum) if data
            if path && File.file?(path)
              Audio.se_play(path,$Settings.sevolume,100)
            else
              pitch=88+ceremony[1].bytes.sum%37
              Audio.se_play('Expedition/city/art/score/spark_small.wav',$Settings.sevolume,pitch)
            end
          end
        end
        resume if clock-ceremony[2]>=4.6
      when :party
        return resume if back || tap(:P)
        turn=axis(:Q,:E)*dt*2.5
        turn+=Math::PI/4 if @click==:turn_right
        turn-=Math::PI/4 if @click==:turn_left
        @model_yaw=(@model_yaw+turn)%(2*Math::PI)
        @index=(index+dx+dy*6)%game.roster.size
        @index=@click.last if @click.is_a?(Array) && @click.first==:select
        @outfit=false if dx!=0 || dy!=0 || (@click.is_a?(Array) && @click.first==:select)
        if tap(:C) || @click==:avatar
          game.avatar=(game.avatar+1)%AVATARS.size
          @outfit=true
        end
        page=tap(:PAGEDOWN) || @click==:page_next ? 1 : tap(:PAGEUP) || @click==:page_prev ? -1 : 0
        @index=((index/30+page)%((game.roster.size+29)/30))*30 if page!=0
        chosen=game.roster.keys[index]
        if (tap(:H) || @click==:held) && game.campaign? && game.bag.key?(chosen)
          available=[nil]+City::Satchel::WEAR.select { |key| game.count_item(key)>0 || game.partner_record(chosen)['held']==key }
          next_held=available[((available.index(game.partner_record(chosen)['held'])||0)+1)%available.size]
          game.equip_item(chosen,next_held);persist;return
        end
        if (tap(:F) || @click==:develop) && game.bag.key?(chosen) && !game.evolution_options(chosen).empty?
          @subject=chosen;@evolution_from=:party
          return menu(:evolution)
        end
        resume if (enter || @click==:equip) && (chosen==game.pet.id || game.swap(chosen))
      when :resident
        @index=(index+dx)%2
        picked=@click.is_a?(Array) && @click.first==:preserve
        if back
          game.finish_room_words
          resume
        elsif enter || tap(:F) || @click==:advance || picked
          game.finish_room_words(picked ? @click.last : index==0)
          resume
        end
      when :evolution
        if back
          return resume if @evolution_from==:play
          return open_bag(2) if @evolution_from==:bag
          return menu(:party,game.roster.keys.index(subject))
        end
        options=game.evolution_options(subject)
        @index=(index+dy)%options.size
        @index=@click.last if @click.is_a?(Array) && @click.first==:method
        option=options.fetch(index)
        if (enter || @click==:confirm) && game.develop(subject,option)
          persist
          if option[0]==:evolve && game.campaign?
            @ceremony=[subject,option[1],clock];@cried=false
            game.sound('evolve');return menu(:ceremony)
          end
          return resume if option[0]==:evolve && game.pet.id==option[1]
          return menu(:party,game.roster.keys.index(option[0]==:evolve ? option[1] : subject))
        end
      when :globe
        globe_input(dt,back,enter)
      when :map
        return atlas_input(back,enter,dx,dy) if game.city?
        return resume if back || tap(:M)
        @index=(index+dy+dx)%game.world.places.size
        @index=@click.last if @click.is_a?(Array) && @click.first==:place
        if enter || @click==:pin
          game.pin=game.pin==index ? nil : index
          resume
        elsif (tap(:F) || @click==:travel) && game.travel(index)
          resume
        end
      when :pause
        @index=(index+dy)%4
        action=enter ? [:back,:music,:title,:quit][index] : @click
        case (back ? :back : action)
        when :back then resume
        when :music then game.music=!game.music; persist
        when :title
          persist
          @playing=false
          choose_slot(@city_slot)
          menu(:title)
        when :quit then persist; exit
        end
      end
    end
    def resume
      if !reel? && game.city? && (route=game.album['itinerary']) && %w[return_rift return_train].include?(route) && !game.endings.key?(route)
        @game=City::Reel.new(game,route,@power)
      end
      menu((game.city? && game.notes) ? :conch : :play)
      show_event if game.city? && game.event
      persist
    end
    # Only the entrance chosen by the player owns a moving pair of leaves.
    # Remain on its exterior until the threshold is open, then save inside.
    DOOR_SECONDS=0.34
    def door_opening(home)
      @entering_home==home ? Motion.ease((clock-@door_start)/DOOR_SECONDS)*4 : 0.0
    end
    def play(dt)
      if @entering_home
        if clock-@door_start>=DOOR_SECONDS
          home=@entering_home
          @entering_home=nil
          persist if game.enter_house(home)
        end
        return
      end
      return show_event if game.city? && game.event
      return open_bag if game.campaign? && tap(:B)
      if game.campaign? && !game.battle? && !game.battle_key
        id=game.pet.id
        options=game.evolution_options(id)
        ready=options.index { |o| o[0]==:evolve && o[3].is_a?(Integer) && game.evolution_rule(id,o)[0] }
        if ready && !game.partner_record(id)['offered_level']
          game.train(id)['offered_level']=true
          @subject=id;@evolution_from=:play;persist
          return menu(:evolution,ready)
        end
      end
      if game.house
        return menu(:pause) if tap(:ESCAPE)
        field_input(dt)
        return menu(:resident) if game.room_text
        return
      end
      home=game.nearest_home
      if home && (tap(:O) || @click==[:home_door,home.id] || (tap(:F) && !game.station))
        @entering_home=home
        @door_start=clock
        return
      end
      return chapter_play(dt) if reel?
      return shelf if game.city? && (tap(:C) || @click==:shelf)
      return menu(:journal,game.abroad? ? 0 : game.task) if game.city? && (tap(:N) || @click==:journal)
      return menu(:pause) if tap(:ESCAPE) || @click==:pause
      if game.city?
        if tap(:H) || @click==:guide
          game.guided=!game.guided
          game.say(game.guided ? '已显示指路点。' : '已收起指路点。',1.35)
          persist
        end
        return open_world(@click.last) if @click.is_a?(Array) && @click.first==:reach
        return open_world if tap(:M) || @click==:map
        return open_atlas(false) if tap(:B) && !game.campaign?
        return open_atlas(true) if tap(:X) || @click==:streetmap
      elsif tap(:M) || @click==:map
        return menu(:map,game.pin || game.zone)
      end
      return menu(:party,game.roster.keys.index(game.pet.id)) if tap(:P) || @click==:party
      field_input(dt)
    end
    def field_input(dt)
      game.approach(@click[1],@click[2]) if @click.is_a?(Array) && @click.first==:visit
      game.walk_to(*@click.last) if @click.is_a?(Array) && @click.first==:walk
      game.lock(@click.last) if @click.is_a?(Array) && @click.first==:lock
      k={walk:[axis(:A,:D),axis(:W,:S)], steer:[axis(:LEFT,:RIGHT),axis(:UP,:DOWN)],
         run:held(:LSHIFT) || held(:RSHIFT), swap:tap(:TAB), dodge:tap(:SPACE),
         use:tap(:F), transform:tap(:U), greet:tap(:Y), auto:tap(:T), heal:tap(:Q), throw:tap(:E), recall:tap(:R),
         0=>held(:J),1=>held(:K),2=>held(:L)}
      if game.campaign?
        if k[:run]
          game.cycle_item(0) if k.delete(:heal)
          game.cycle_item(1) if k.delete(:throw)
        end
        slot=(1..6).find { |n| tap(:"NUMBER_#{n}") }
        k[:slot]=game.bag.keys[slot-1] if slot
      end
      if (Input.trigger?(Input::MOUSERIGHT) || (game.campaign? && tap(:R))) && mouse[0]>=0
        k[:recall]=false
        k[:post]=@canvas.world_point(*mouse)
      end
      k[@click]=true if @click.is_a?(Symbol) || @click.is_a?(Integer)
      k[:follow_gap]=@canvas.companion_spacing(game) unless game.battle?
      k[:greet]=@canvas.greeting_spacing(game) if k[:greet]
      game.tick(dt,k)
      show_event if game.city? && game.event
      persist if (game.saving || clock>=@next_save) && !@read_only
    end
    def persist
      return if @read_only
      @store.write(game.snapshot)
      @error=nil
      game.saved!
      @next_save=clock+7
    rescue SystemCallError, IOError => e
      warn "AzureIsland: #{e.message}"
      @error="保存失败。请检查磁盘空间和目录权限，游戏稍后会重试。"
      game.saved!
      @next_save=clock+6
    end
    def audio
      track=nil
      if game.music && $Settings.volume>0
        track=if mode==:title
          'Reborn Theme'
        elsif game.city?
          city_music
        else
          'Atmosphere- '+%w[Explore Pine Kindling Ametrine Crystal Waves][game.zone]
        end
      end
      if track!=@track
        if track
          source=track.start_with?('score/') ? "Expedition/city/art/#{track}.wav" : "Audio/BGM/#{track}.ogg"
          Audio.bgm_play(source,($Settings.volume*0.35).round,100)
        else
          Audio.bgm_stop
        end
        @track=track
      end
      if game.music && $Settings.sevolume>0
        game.sounds.each do |n|
          pcm="Expedition/audio/#{n}.wav"
          source=File.file?(pcm) ? pcm : "Audio/SE/PRSFX- #{n}.ogg"
          source="Expedition/city/art/score/#{n}.wav" if File.file?("Expedition/city/art/score/#{n}.wav")
          Audio.se_play(source,($Settings.sevolume*0.42).round,100)
        end
      end
      game.sounds.clear
    end
  end
end
