# Native visuals, navigation, journal and restart on a fresh disposable slot.
# Battles and paths are exercised in kanto_test.rb; fast-forward them here.
module RebornTask::BookDriver
  C=Azure::City
  def elapsed; 1.0/30; end
  def tap(k); @press==k; end
  def held(k); @press==k; end
  def main
    @driver=Fiber.new { check_library }
    super
  rescue StandardError => e
    STDERR.write("Book #{mode}, #{@where}: #{e.full_message}\n")
    STDERR.flush
    exit! 1
  end
  def poll
    super
    @click=@press=nil; @mouse=[-1,-1]
    @driver.resume
  end
  def press(key=nil); @press=key; Fiber.yield; end
  def plate(name)
    14.times { press }
    if name=='misty-2'
      x,y,dir,placement=@canvas.story_mark(:gyarados,*game.waypoint)
      raise 'Gyarados is on the platform' if game.world.open?(x.round,y.round)
      hit=@canvas.buttons.reverse.find { |key,_,_,_,_,sprite| key==:cue && sprite }
      raise 'No selectable Gyarados surface' unless hit
      left,_,wide,=@canvas.sprite_bounds(hit.last)
      right=left+wide
      raise 'Gyarados covers the switch' unless right < @canvas.sx(game.waypoint[0])-24
    end
    image=Graphics.snap_to_bitmap
    image.to_file(File.join(RebornTask::STAGING,"kanto-#{name}.png"))
    image.dispose
  end
  def enact(s)
    @where=s.key
    shelf(s.tab,C::Stories::TABS[s.tab].index(s))
    press
    plate("book-#{s.key}") if %w[dawn 2009 twin].include?(s.key)
    if s.key=='fold'
      press(:I)
      raise 'No clues' unless mode==:threads
      plate("clues")
      press(:ESCAPE)
    end
    press(:F)
    raise "Unexpected lock #{s.key}" unless reel?
    while reel?
      num=game.n
      @where="#{s.key} #{num}"
      if mode==:play
        game.move_party(*game.waypoint)
        press
        if %w[ash-4 misty-2 twin-1 serena-1 2007-2].include?("#{s.key}-#{num}")
          plate("#{s.key}-#{num}")
        end
        press(:F)
        if game.kind=='song'
          game.pattern.chars.each { |key| press(key.to_sym) }
        end
        if game.battle_key && %w[red misty brock].include?(s.key)
          15.times { press }
          press(:K)
          plate("battle-#{s.key}-#{num}")
        end
        unless game.event
          game.speak
          show_event
        end
        press
      end
      if s.key=='call' && num.zero?
        press(:F)
        press(:ESCAPE)
        raise 'lost page' unless mode==:shelf && game.pending['call']['page']==1
        press(:F)
        raise 'resume' unless mode==:dialogue && page==1
      end
      while mode==:dialogue && game.n==num
        if choice_open
          8.times { press }
          press(:F)
        else
          @faces ||= {}
          who=lines[page][0]
          if [:ash,:misty,:brock,:dawn,:serena].include?(who) && !@faces[who]
            plate("face-#{who}")
            @faces[who]=true
          end
          if s.key=='twin' && num==1 && page==1
            plate('recognized')
          elsif s.key=='rest' && num==2 && page==0
            plate('cynthia')
          end
          press(:F)
        end
      end
    end
    raise 'Missing testimony' unless game.endings.key?(s.key)
  end
  def check_library
    setup_slot(:probe,C::Run,C::Grid.new("Expedition/streets/city.json"),"ReelsProbe.json")
    choose_slot(:probe)
    @playing=true
    game.complete while game.event
    C::TIDE_ORDER.each { |id| game.record[id.to_s]=0 }
    resume
    press(:C)
    raise 'No shelf' unless mode==:shelf && book.key=='call'
    plate('invitation')
    # Inspect every scene, including formats that use local battler sheets.
    # ReturnDriver follows the two continuing main-story chapters through the iron gate.
    order=(%w[call twin]+C::Stories::ALL.keys)-%w[return_rift return_train]
    order.uniq.each { |id| enact(C::Stories::ALL.fetch(id)) }
    shelf(3,game.endings.keys.reverse.index('twin'))
    press(:F)
    raise 'Cannot read' unless mode==:readout && readout.any? { |_,_,t| t.include?('汝三人') }
    plate('transcript')
    press(:ESCAPE);press(:ESCAPE)
    raise 'Stuck' unless mode==:play && !reel?
    data=C::Run.new(game.world,@power,@store.read)
    raise 'No saved record' unless data.endings==game.endings
    raise 'Missing television close-up' unless @faces.size==5
    RebornTask.finish(profile:RTP.getSaveFolder,chapters:data.endings.size,
                      cues:data.endings.keys.sum { |id| C::Stories::ALL.fetch(id).cues.size },isolated:true)
  end
end
