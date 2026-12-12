# Temporary in-engine driver. Warps between scenes to keep the rendering
# test short. city_test.rb exercises the routes between these same scenes.
module RebornTask::CityDriver
  def main
    $Settings.volume=$Settings.sevolume=1
    @frames=0
    @run=0
    @pictures={}
    @fights=[]
    @endings=[]
    @island=slots[:island][:store].read
    super
  rescue StandardError => e
    STDERR.write("city #{@frames} #{mode} #{game.step}: #{e.full_message}\n")
    STDERR.flush
    STDOUT.flush
    exit! 1
  end
  def elapsed; mode==:dialogue && current_shot ? 0.10 : 1.0/30; end
  def tap(key)
    super if @frames<100
    @press==key
  end
  def held(key); (@down||[]).include?(key); end
  def photo(name)
    return if @pictures[name]
    b=Graphics.snap_to_bitmap
    @pictures[name]=[b.width,b.height]
    b.to_file(File.join(RebornTask::STAGING,"city-#{name}.png"))
    b.dispose
  end
  def poll
    super
    @mouse=[-1,-1]; @click=@press=nil; @down=[]
    @frames+=1
    raise "Stalled #{@phase.inspect}" if @frames>9600
    phase=[mode,game.current,game.battle_key,game.battle?,game.event,choice_open,city_slot,(mode==:dialogue ? page : nil)]
    @t=phase==@phase ? @t+1 : 0
    @phase=phase
    if @last_location!=[city_slot,game.current]
      @last_location=[city_slot,game.current]
      STDERR.puts "City #{@frames} #{city_slot} #{game.current}"
    end
    raise "Stalled #{phase.inspect}" if @t>400
    if @actions && !@actions.empty?
      expect,key,shot=@actions.shift
      raise "Expected #{expect} got #{mode}" unless mode==expect
      photo(shot) if shot
      @press=key
      return
    end
    case mode
    when :title
      return if @t<2
      photo('title')
      if @run==1 && city_slot==:city
        @press=:RIGHT
      else
        raise 'City slot overwritten' if started
        @press=:RETURN
      end
    when :dialogue
      next_page
    when :play
      next_goal
    when :evolution then @press=:ESCAPE
    when :conch
      photo('conch') if @t==2
      @press=[:J,:L,:K,:J][@t]
    when :pause
      @click=:title
    end
  end
  def next_page
    if choice_open
      return if clock-changed_at<0.25
      photo("choice-#{script_id}") if [:case,:broadcast,:hall].include?(script_id)
      selected={night_message:@run,train:1-@run,hall:2,case:@run,ledger:@run,uplink:@run,broadcast:@run}
      @click=[:vote,selected.fetch(script_id,0)]
    else
      snap={night_message:3,train:1,crash:2,wreck:0,gym:0,quay:6,factory:0,ledger:2,park:0,account:0,home:2}
      if @run==0 && snap[script_id]==page
        return if clock-changed_at<0.15 || (script_id==:crash && impact_at && clock-impact_at<0.96)
        photo("dialog-#{script_id}")
      end
      cue=lines[page][4]
      if cue && !@pictures[cue]
        return if clock-changed_at<(cue==:answer ? 1.88 : 0.25)
        photo(cue)
      end
      sc=current_shot
      if sc && %w[knob ticket_back act_title track_ear].include?(sc['cue']) && clock-changed_at>0.12
        photo(sc['cue'])
      end
      @press=:F
    end
  end
  def next_goal
    id=game.current
    if game.battle_key || game.battle?
      @fights << id if game.battle_key && @t==0
      @down=%i[J K L]
      @press=:Q if [game.hero.hp,game.pet.hp].min<=69
      if game.battle_key && @t==2
        raise 'Camera failed to zoom' if game.zoom<1.3
        photo("fight-#{id}")
      end
      9.times do
        break unless game.battle_key || game.battle?
        keys={0=>true,1=>true,2=>true,heal:[game.hero.hp,game.pet.hp].min<=70}
        reserve=game.bag.reject { |id,_| id==game.pet.id }.max_by(&:last)
        keys[:slot]=reserve[0] if reserve && game.pet.hp<game.pet.max*0.55 && reserve[1]>game.pet.hp+20
        game.tick(1.0/30,keys)
      end
    elsif id==:wreck
      photo('station') if @t==3
      @down=[:D]
      @press=:F if game.station==:wreck
    elsif Azure::City::PADS.key?(id)
      a,b=Azure::City::PADS[id]
      game.move_party(*b) if @t==0
      photo(id.to_s) if @t==19
      raise "Can't order partner" if @t==1 && !game.order(*a)
    elsif game.done?(:home)
      if !@journal
        @journal=true
        @press=:N
        @actions=[[:journal,:TAB,'journal'],[:log,:RETURN,'log'],[:dialogue,:ESCAPE],
                  [:log,:ESCAPE],[:play,:M],[:globe,:T,'world'],[:globe,:Z,'cosmos'],[:globe,:B],[:map,:TAB,'map'],[:map,:X,'local'],[:play,:P],[:party,:P,'party']]
      else
        aftercare
      end
    elsif game.portal?
      game.move_party(*game.waypoint)
      raise "Door blocked at #{id}" unless game.station==game.next_exit
      @press=:F;@phase=nil
    elsif @t==0
      x,y=game.waypoint
      game.move_party(*game.world.nearest(x,y+1.2))
      game.hero.dir=3
    elsif @t>=13
      raise "Unexpected interaction #{game.station} at #{id}" unless game.station==id
      photo(id.to_s) if %i[hall gym factory park school quay shelter].include?(id)
      @press=:F
    end
  end
  def aftercare
    id=[game.step,:bridge,:bell,:trade,:bell_done,:light,:short].find { |k| !game.done?(k) }
    if id
      if @t==0
        u,v=game.location(id)
        game.move_party(*game.world.nearest(u,v+1.16))
      elsif @t>=13
        raise "Cannot visit #{id}" unless game.station==id
        photo(id.to_s) if [:after0,:after1].include?(id)
        @press=:F
      end
    else
      raise 'Missing side quest' unless game.scarf? && game.done?(:light_done)
      raise 'Ferry failed' unless (slots[:island][:game].bag.keys-game.bag.keys).empty?
      @run==0 ? fieldwork : finish_route
    end
  end
  def fieldwork
    sequence=[:blanket,:seedling,:seed_home,:melody,:ferryman,:plume,:foresight,:braid,
              :fox,:boxer,:ice_on,:wings,:coil_on,:root_on,:prism_on,:ages]
    id=sequence.find { |k| !game.done?(k) }
    unless id
      raise 'Missing local partners' unless ((Azure::CITY_SPECIES.keys-['magnemite'])-game.bag.keys).empty?
      return finish_route
    end
    k=Azure::City::FINDINGS.fetch(id,id)
    actor={ice:'cyndaquil',coil:'pikachu',root:'bulbasaur',prism:'mudkip',years:'cyndaquil',sky:'zorua'}[k]
    if @t==0
      game.move_party(*Azure::City::POINT[k])
      game.hero.dir=3
      game.supply
    elsif actor && game.pet.id!=actor
      game.swap(actor)
    elsif @t>=14
      photo("path-#{k}")
      if Azure::City::ASPECTS.key?(k)
        @down=[:J]
      else
        @press=:F
      end
    end
  end
  def finish_route
    persist
    copy=Azure::City::Run.new(game.world,@power,@store.read)
    raise 'Incomplete city story' unless copy.done?(:home) && copy.badge_count==2 && copy.snapshot==game.snapshot
    @endings << copy.ending
    if @run==0
      @first=@store.read
      @run=1
      @press=:ESCAPE
      return
    end
    raise 'Wrong endings' unless @endings==Azure::City::ENDINGS
    raise 'Missing encounter' unless @fights.uniq.sort==Azure::City::WAVES.keys.sort
    raise 'Wrong resolution' unless @pictures['station']==[2560,1536]
    raise 'Slot A changed' unless slots[:city][:store].read==@first
    raise 'Island save changed' unless slots[:island][:store].read==@island
    RebornTask.finish(profile:RTP.getSaveFolder,badges:copy.badge_count,endings:@endings,
                      encounters:@fights.uniq,modes:%w[journal log dialogue map globe party],
                      resolution:@pictures['station'],frames:@frames,isolated:true)
  end
end
