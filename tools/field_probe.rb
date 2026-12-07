# Lives outside the disposable .app and never ships. Inject keys through the
# same scene control method; check state and take native framebuffer captures.
module RebornTask::IslandDriver
  def main
    # Run the audio code paths at near-silent test volume, only in this profile.
    $Settings.volume=$Settings.sevolume=1
    super
  rescue StandardError => e
    warn e.full_message
    exit! 1
  end
  def elapsed; 1.0/60; end
  def tap(key)
    super if @step<40 # validate native key names too
    key=={4=>:DOWN,5=>:RETURN,11=>:M,16=>:M,17=>:P,19=>:C,22=>:P,25=>:ESCAPE,
          32=>:ESCAPE,235=>:Q,350=>:E,372=>:F}[@step]
  end
  def held(key)
    super if @step<40
    (key==:E && @step==20) || (key==:D && (35..157).include?(@step)) ||
      (key==:UP && (141..153).include?(@step)) ||
      (key==:J && (@step==180 || (235..308).include?(@step))) ||
      (key==:L && (@step==251 || @step==571)) ||
      (key==:K && @step==444) || (key==:LEFT && (379..398).include?(@step))
  end
  def photo(name)
    b=Graphics.snap_to_bitmap
    @resolution=[b.width,b.height]
    b.to_file(File.join(RebornTask::STAGING,"field-#{name}.png"))
    b.dispose
  end
  def poll
    super
    @mouse=[-1,-1]; @click=nil
    @step=(@step||0)+1
    name={4=>'title',10=>'camp',15=>'map',19=>'team',21=>'outfit',31=>'help',
          175=>'warning',187=>'fight',260=>'discharge',358=>'capture',
          445=>'guardian',453=>'flame',493=>'sea',567=>'maze',584=>'ambush',694=>'lighthouse'}[@step]
    if @step==21
      raise 'Outfit model did not turn' unless outfit && model_yaw>0.34 && @canvas.buttons.any? { |b| b[0]==:turn_left }
    end
    photo(name) if name
    @zoom=game.zoom if @step==187
    @manual=game.manual>game.time && game.pet.y < game.hero.y-0.65 if @step==154
    @windup=true if game.wild.first.cast
    if @step==236
      @item_check=game.potions==5 && game.cooldown(0)>0.6
    end
    if @step.between?(510,562)
      now=Process.clock_gettime(Process::CLOCK_MONOTONIC)
      (@frame_times||=[]) << now-@tick_time if @tick_time
      @tick_time=now
    end
    case @step
    when 361
      check_first_battle
      game.land(3)
      game.swap('cyndaquil')
      game.hero.y-=1
    when 475
      raise 'Shrine did not start a fight' unless game.battle? && game.zoom>1.33
      game.land(5)
    when 500
      game.land(1)
      game.hero.x,game.hero.y=game.world.scarf
      game.hero.y+=5
      game.together
      game.swap('mudkip')
      game.reset_camera
      game.refresh
    when 600
      attackers=game.near.count { |w| w.aggro }
      raise 'Missing maze pack' unless attackers>=2
      median=@frame_times.sort[@frame_times.size/2]
      @stats.merge!(maze_attackers:attackers,frame_ms:(median*1000).round(2))
      test_lighthouse
    when 700
      persist
      copy=Azure::Game.new(game.world,@power,@store.read)
      raise 'Missing Mew or guardians' unless copy.flags.size==3 && copy.bag.key?('mew')
      RebornTask.finish(@stats.merge(guardians:copy.flags,mew:true))
    end
  end
  def test_lighthouse
    [4,2,3].each do |i|
      game.land(i)
      game.swap(i==3 ? 'cyndaquil' : 'mudkip')
      game.hero.y-=1
      game.tick(1.0/30,use:true)
      1600.times do
        game.tick(1.0/30,2=>true,1=>true,0=>true,heal:[game.pet.hp,game.hero.hp].min<=68)
        break unless game.battle?
      end
      raise "Trial #{i} failed" unless game.flags.include?(i)
    end
    game.land(5)
    game.swap('pikachu')
    game.hero.y-=1
    game.hero.dir=3
    game.tick(1.0/60,use:true)
  end
  def check_first_battle
    persist
    same=Azure::Game.new(game.world,@power,@store.read).snapshot == game.snapshot
    report={resolution:@resolution,zoom:@zoom,manual:@manual,windup:@windup,
            item_skill:@item_check,joined:game.bag.key?("eevee"),save:same,
            profile:RTP.getSaveFolder,power:@power[:THUNDERBOLT]}
    tests=[:manual,:windup,:item_skill,:joined,:save]
    raise "Island check failed #{report}" unless @zoom>1.33 && @resolution==[2560,1536] && tests.all? { |k| report[k] }
    @stats=report
  end
end
