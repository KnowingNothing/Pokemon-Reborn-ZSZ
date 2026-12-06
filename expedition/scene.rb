module Azure
  class Scene
    attr_reader :game,:clock,:mode,:started,:index,:mouse,:error

    def initialize
      @world=World.new('Expedition/land/island.json')
      @power=MOVES.values.flatten(1).each_with_object({}) do |(key,_),out|
        out[key]=$cache.moves.fetch(key).basedamage
      end
      @store=Save.new(RTP.getSaveFolder)
      begin
        state=@store.read
        @game=Game.new(@world,@power,state)
        @started=!!state
      rescue JSON::ParserError, KeyError, RuntimeError, TypeError, SystemCallError, NoMethodError => e
        warn "AzureIsland: #{e.message}"
        @error='探险存档无法读取，本次可试玩但不会覆盖旧存档。'
        @read_only=true
        @game=Game.new(@world,@power)
      end
      @clock=@next_save=0.0
      @mouse=[-1,-1]
      menu(:title)
    end
    def menu(mode,index=0)
      @mode=mode; @index=index
    end
    def main
      previous=[$ResizeFactorMul,$ResizeOffsetX,$ResizeOffsetY,Graphics.frame_rate,Graphics.show_cursor]
      $ResizeFactorMul,$ResizeOffsetX,$ResizeOffsetY=100,0,0
      Graphics.resize_screen(W,H)
      Graphics.scale=0.78 unless Graphics.fullscreen
      Graphics.center
      Graphics.frame_rate=60
      Graphics.show_cursor=true
      System.set_window_title('宝可梦 重生 · 蔚蓝探险队')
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
      Graphics.frame_rate=rate
      Graphics.show_cursor=cursor
      System.set_window_title(GAMETITLE)
      pbSetResizeFactor($Settings.screensize)
    end
    def elapsed
      now=Process.clock_gettime(Process::CLOCK_MONOTONIC)
      dt=now-@stamp
      @stamp=now
      dt.clamp(0.001,0.055)
    end
    def poll
      @mouse=Input.mouse_in_window? ? [Input.mouse_x,Input.mouse_y] : [-1,-1]
      @click=Input.trigger?(Input::MOUSELEFT) ? @canvas.click(*mouse) : nil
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
        game.say(game.contours ? '人物轮廓已平滑。' : '已切换为原始像素。',1.6) if mode==:play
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
        @index=(@index+dy)%2
        exit if back
        action=enter ? [:start,:classic][index] : @click
        if action==:classic
          $scene=azure_classic_title
        elsif action==:start
          @playing=@started=true
          menu(:play)
          persist
        end
      when :party
        return resume if back || tap(:P)
        @index=(index+dx+dy*6)%SPECIES.size
        @index=@click.last if @click.is_a?(Array) && @click.first==:select
        game.avatar=(game.avatar+1)%AVATARS.size if tap(:C) || @click==:avatar
        chosen=SPECIES.keys[index]
        resume if (enter || @click==:equip) && (chosen==game.pet.id || game.swap(chosen))
      when :map
        return resume if back || tap(:M)
        @index=(index+dy+dx)%PLACES.size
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
        when :title then persist; @playing=false; menu(:title)
        when :quit then persist; exit
        end
      end
    end
    def resume
      menu(:play)
      persist
    end
    def play(dt)
      return menu(:pause) if tap(:ESCAPE) || @click==:pause
      return menu(:map,game.pin || game.zone) if tap(:M) || @click==:map
      return menu(:party,SPECIES.keys.index(game.pet.id)) if tap(:P) || @click==:party
      game.lock(@click.last) if @click.is_a?(Array) && @click.first==:lock
      k={walk:[axis(:A,:D),axis(:W,:S)], steer:[axis(:LEFT,:RIGHT),axis(:UP,:DOWN)],
         run:held(:LSHIFT) || held(:RSHIFT), swap:tap(:TAB), dodge:tap(:SPACE),
         use:tap(:F), auto:tap(:T), heal:tap(:Q), throw:tap(:E), recall:tap(:R),
         0=>held(:J),1=>held(:K),2=>held(:L)}
      if Input.trigger?(Input::MOUSERIGHT) && mouse[0]>=0
        k[:post]=@canvas.world_point(*mouse)
      end
      k[@click]=true if @click.is_a?(Symbol) || @click.is_a?(Integer)
      game.tick(dt,k)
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
        track=mode==:title ? 'Breeze' : %w[Explore Pine Kindling Ametrine Crystal Waves][game.zone]
      end
      if track!=@track
        if track
          Audio.bgm_play("Audio/BGM/Atmosphere- #{track}.ogg",($Settings.volume*0.35).round,100)
        else
          Audio.bgm_stop
        end
        @track=track
      end
      if game.music && $Settings.sevolume>0
        game.sounds.each { |n| Audio.se_play("Audio/SE/PRSFX- #{n}.ogg",($Settings.sevolume*0.42).round,100) }
      end
      game.sounds.clear
    end
  end
end
