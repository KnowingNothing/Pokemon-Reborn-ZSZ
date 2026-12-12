module Azure
  class Scene
    attr_reader :slots,:city_slot,:script_id,:lines,:page,:opts,:choice_open,:replay,:changed_at,:impact_at
    def setup_slot(key,klass,world,file,legacy=nil)
      store=Save.new(RTP.getSaveFolder,file)
      slot=@slots[key]={store:store}
      state=store.read
      state=Save.new(RTP.getSaveFolder,legacy).read if !state && legacy
      slot[:game]=klass.new(world,@power,state)
      slot[:started]=!!state
    rescue JSON::ParserError, KeyError, RuntimeError, TypeError, SystemCallError, NoMethodError => e
      warn "#{file}: #{e.message}"
      slot[:error]='此模式的存档无法读取。本次可以试玩，不会覆盖旧存档。'
      slot[:game]=klass.new(world,@power)
    end
    def choose_slot(key)
      @slot=key
      @game,@store,@started,@error=@slots.fetch(key).values_at(:game,:store,:started,:error)
      @read_only=!!@error
      @replay=@impact_at=nil
    end
    attr_reader :miss_until
    def play_note(name)
      Audio.se_play("Expedition/city/art/#{name}.wav",($Settings.sevolume*0.86).ceil,100) if game.music && $Settings.sevolume>0
    end
    def line_cue
      play_note('horn') if script_id==:melody && page==2
      play_note('note2') if script_id==:ice_on && page==0
      shot=current_shot
      play_note('score/'+shot['sound']) if shot && shot['sound']
      cue=lines.fetch(page)[4]
      if [:ask,:answer].include?(cue) && game.music && $Settings.sevolume>0
        Audio.se_play("Expedition/city/art/#{cue}.wav",($Settings.sevolume*0.85).ceil,100)
      end
    end
    def show_event(old=nil)
      @script_id=old || game.event
      @replay=old
      progress=game.record
      if old
        keys=progress.keys.take(progress.keys.index(old.to_s)+1)
        progress=progress.slice(*keys)
      end
      if reel?
        @opts=game.cue.options
        @lines=game.lines
      else
        @opts=City::SCRIPT.fetch(script_id)[:options]
        @lines=City.lines(script_id,progress)+game.added_testimony(script_id,!!old)
      end
      @page=old ? 0 : [game.page,lines.size-1].min
      @changed_at=clock
      @choice_open=false
      menu(:dialogue)
      line_cue
    end
    def current_shot
      mode==:dialogue && lines && lines[page] && lines[page][5]
    end
    def previous
      @page=[page-1,0].max unless choice_open
      game.page=page unless replay
      @choice_open=false
      @changed_at=clock
      line_cue
    end
    def dialogue_input(back,enter,dx,dy)
      if back || (reel? && (tap(:C) || @click==:pause))
        if reel? && game.itinerary? && !choice_open
          persist; @game=game.owner; game.album.delete('itinerary'); return resume
        end
        return shelf if reel? && !choice_open
        return menu(:log,@log_index) if replay
        return previous if choice_open
        persist
        return menu(:pause)
      end
      advance=enter || tap(:F) || @click==:advance
      shot=current_shot
      if shot && !choice_open && dx>=0 && @click!=:previous
        age=clock-changed_at
        if shot['kind']=='knob'
          return unless tap(:F) || @click==:knob
          advance=true
        elsif shot['kind'] && !%w[instruction insert].include?(shot['kind'])
          return if age<shot.fetch('seconds',1)
          advance=true
        elsif age<shot.fetch('seconds',0)
          return
        end
      end
      if choice_open
        horizontal=City::CUTS.dig(script_id,"choice_ui")=="adoption" ? dx : 0
        @index=(index+dy+horizontal)%opts.size
        return previous if (dx<0 && horizontal==0) || @click==:previous
        if @click.is_a?(Array) && @click.first==:vote
          @index=@click.last
          advance=true
        end
        # A quick double tap cannot accidentally commit the first choice.
        return unless advance && clock-changed_at>0.22
        commit_dialog(index)
      elsif dx<0 || @click==:previous
        previous
      elsif advance || dx>0
        @changed_at=clock
        if page+1<lines.size
          @page+=1
          line_cue
          game.page=page unless replay
          persist if !replay && clock>=@next_save
          if !replay && script_id==:quay && page==5
            game.sound("Water Pulse")
          end
        elsif replay
          menu(:log,@log_index)
        elsif !opts.empty?
          @choice_open=true; @index=0
        else
          commit_dialog(0)
        end
      end
    end
    def commit_dialog(pick)
      return chapter_commit(pick) if reel?
      if script_id==:brake
        @impact_at=clock

      elsif script_id==:bridge && pick==0
        friends=slots[:island][:game].bag.keys-game.bag.keys
        friends.each { |id| game.recruit(id) }
        game.say(friends.empty? ? "码头还没有新伙伴。去蔚蓝岛收服后可以再来。" : "有 #{friends.size} 位伙伴抵达重生市。按 P 查看。",4)
      end
      hidden=City::PORTS.values.select { |p| p.unlock && !game.port_found?(p) }
      game.complete(pick)
      found=hidden.select { |p| game.port_found?(p) }
      unless found.empty?
        @notice=[game,found,clock+10]
      end
      resume
    end
    def new_port
      @notice[1].first if @notice && @notice[0]==game && clock<@notice[2]
    end
    def history; game.record.keys.reverse.map(&:to_sym); end
    def journal_input(back,enter,dx,dy)
      if mode==:ecology
        return menu(:journal) if back || tap(:E)
        @index=(index+dy)%City::Satchel::ECOLOGY.size
        if @click.is_a?(Array) && @click.first==:eco
          @index=@click.last;enter=true
        end
        if (enter || tap(:F)) && (key=game.ecology_goal(index))
          game.track(1) if index==1
          xy=game.location(key)
          game.mark_destination(game.world.zone(*xy),xy)
          return resume
        end
        return
      end
      return menu(:ecology) if tap(:E) || @click==:ecology
      return shelf(3) if tap(:C) || @click==:witnesses
      if back || tap(:N)
        @replay=nil
        return resume
      end
      if dx!=0 || tap(:TAB) || @click==:tab
        @replay=nil
        return mode==:journal ? menu(:log,0) : menu(:journal,game.abroad? ? 0 : game.task)
      end
      items=mode==:journal ? 3 : history.size
      return if items.zero?
      @index=(index+dy)%items
      if @click.is_a?(Array) && @click.first==:entry
        @index=@click.last; enter=true
      elsif @click==:next_page || @click==:prev_page
        @index=(index+(@click==:next_page ? 8 : -8)).clamp(0,items-1)
      end
      return unless enter
      if mode==:journal
        if game.abroad?
          return open_world(:reborn) if index==1
          return open_world if index==2
          game.clear_marker
        else
          game.track(index)
        end
        resume
      else
        @log_index=index
        show_event(history[index])
      end
    end
    def city_music
      if reel?
        return 'Battle- Rival' if game.battle_key
        return 'Atmosphere- '+City::SET_MUSIC.fetch(game.zone) if City::SETS.key?(game.zone)
      end
      if cut=City::CUTS[(mode==:dialogue ? script_id : (game.battle_key || game.step))]
        if mode==:dialogue && script_id==:brake
          return nil if lines.take(page+1).any? { |line| line[5] && line[5]['bgm']=='STOP' }
        end
        return 'score/'+City::CUT_MAPS.fetch(cut['map']).fetch('bgm')
      end
      b=game.battle_key
      return 'Battle- Rival' if b==:cain
      return 'Battle- Legendary' if [:years,:flight].include?(b)
      return 'Battle- Gym' if [:gym,:school].include?(b)
      return 'Battle- Meteor Admin' if b==:park
      return 'Battle- Meteor' if [:factory,:east,:west].include?(b)
      return 'Atmosphere- Breath' if [:train,:brake].include?(game.step)
      return 'Atmosphere- Triumph' if game.event==:home
      return 'Atmosphere- Reconnect' if [:shelter,:account,:last].include?(game.event)
      return 'Atmosphere- '+City::WILDS.fetch(game.zone) if City::WILDS.key?(game.zone)
      rooms=%w[Smoke Pine Waves Flux Majesty Copper Serenity Mirage Peaks Waves Majesty]
      return 'Atmosphere- '+rooms.fetch(game.zone-8) if game.zone>=8
      z=%w[Peridot Opal Peridot Obsidia Coral Onyx Lapis Obsidia][game.zone]
      stem=game.morning? && %w[Peridot Opal Obsidia].include?(z) ? 'White' : 'Reborn'
      "#{stem}- #{z}"
    end
  end
end
