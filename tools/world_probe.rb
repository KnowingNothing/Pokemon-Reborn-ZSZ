# Native rendering/input test in a throwaway case, separate even from test A/B.
# Long walks are shortened here. city_test covers the complete paths.
module RebornTask::GlobeDriver
  C=Azure::City
  def elapsed; 1.0/30; end
  def tap(k); @press==k; end
  def held(k); false; end
  def main
    @driver=Fiber.new { play_world }
    super
  rescue StandardError => e
    STDERR.write("World #{mode} #{game.current}: #{e.full_message}\n")
    STDERR.flush
    exit! 1
  end
  def poll
    super
    @click=@press=nil; @mouse=[-1,-1]
    @driver.resume
  end
  def key(key=nil)
    @press=key
    Fiber.yield
  end
  def wait_frames(n)
    n.times { key }
  end
  def picture(name)
    image=Graphics.snap_to_bitmap
    image.to_file(File.join(RebornTask::STAGING,"world-#{name}.png"))
    image.dispose
  end
  def read_pages(id)
    raise "Missing #{id}" unless mode==:dialogue && script_id==id
    while mode==:dialogue
      if choice_open
        wait_frames(10)
        picture("#{id}-choice")
        @click=[:vote,id==:verdict ? 1 : 0]
        key
      else
        if {greet:1,breath:5,hinge:1,verdict:8,supper:2}[id]==page
          wait_frames(7)
          picture("page-#{id}")
        end
        key(:F)
      end
    end
  end
  def toward(id)
    x,y=game.location(id)
    u,v=[[1.75,0.56],[1.8,0],[0,1.6],[-1.77,0.3],[0,0]].map { |a,b| [x+a,y+b] }.find { |pt| game.world.walk?(*pt) }
    game.move_party(u,v)
    game.hero.face(x-u,y-v)
    game.say('',0)
    wait_frames(34)
    picture(id)
    key(:F)
    read_pages(id)
  end
  def play_world
    setup_slot(:probe,C::Run,C::Grid.new("Expedition/streets/city.json"),"WorldProbe.json")
    choose_slot(:probe)
    @playing=true
    game.complete while game.event
    game.begin_event(:bell)
    game.complete
    game.land(6)
    resume
    key(:M)
    raise 'Home invitation' unless compass.port.key==:homeport
    picture("earth")
    key(:Z);picture("zoom")
    key(:F)
    raise 'Voyage' unless game.zone==17
    key(:X);picture("port");key(:ESCAPE)
    %i[greet parcel bowl breath banyan].each { |k| toward(k) }
    key(:M);key(:T)
    picture("door");key(:F)
    raise 'God court' unless game.zone==18
    %i[landing amber stranger moon].each { |k| toward(k) }
    raise 'Separate viewpoints' unless game.second_voice?
    toward(:sun)
    204.times do
      break if mode==:dialogue
      key
      picture('pair') if game.patience.to_f.between?(0.58,0.61)
    end
    read_pages(:hinge)
    key(:M);picture("temples");key(:ESCAPE)
    key(:N);picture('journal');key(:ESCAPE)
    toward(:verdict)
    toward(:supper)
    key(:M)
    @click=@canvas.click(*compass.project(*C::PORTS[:names].uv))
    key
    raise 'Map clicks' unless compass.port.key==:names
    picture('letter')
    key(:F)
    raise 'Signal is not fast travel' unless mode==:globe && game.zone==17
    @click=@canvas.click(*compass.project(*C::PORTS[:reborn].uv))
    key;key(:F)
    raise 'Return or interrupted quest' unless game.current==:trade && game.zone==6
    persist
    copy=C::Run.new(game.world,@power,@store.read)
    raise 'Save' unless copy.done?(:supper) && copy.snapshot==game.snapshot
    RebornTask.finish(profile:RTP.getSaveFolder,ports:C::PORTS.size,case:copy.step,
                      restored:copy.current,ending:copy.record['verdict'],isolated:true)
  end
end
