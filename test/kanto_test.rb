class KantoTest < Minitest::Test
  include Azure::City
  DT=1.0/24
  def setup
    @world=Grid.new(CityTest::MAP)
    @g=Run.new(@world)
    @g.complete while @g.event
  end
  def load_copy(g)
    Run.new(@world,{},JSON.parse(JSON.generate(g.snapshot)))
  end
  def play(id,vote=0,restart=false)
    s=Stories::ALL.fetch(id)
    assert_empty @g.missing(s)
    r=Reel.new(@g,id)
    before=@g.snapshot.reject { |k,_| k==:stories }
    while !r.finished
      c=r.cue
      msg="#{id}:#{r.n} #{c.goal}"
      assert @world.walk?(r.hero.x,r.hero.y),msg
      unless r.event
        assert @world.open?(*c.spot),msg
        assert r.walk_to(*c.spot),msg
        1700.times do
          r.tick(DT,run:true)
          break unless r.walking
        end
        assert r.station || r.event,msg
        unless r.event
          case r.kind
          when 'song'
            r.rhythm('JKL'.index(r.pattern[0]))
            r.rhythm(('JKL'.index(r.pattern[1])+1)%3)
            assert_equal 0,r.count
            r.pattern.chars.each { |k| r.rhythm('JKL'.index(k)) }
          when 'cast'
            100.times do
              r.tick(DT,0=>true,follow_gap:4.6)
              break if r.lit
            end
          when 'planes'
            r.tick(DT,use:true)
            assert r.turn_plane
            r.move_party(*r.pair)
            r.tick(DT,use:true)
          when 'hold','meet','duo'
            r.tick(DT,use:true)
          when 'fight'
            r.tick(DT,use:true)
            assert r.battle_key
            peak=1
            1600.times do |j|
              if j%25==4 && !r.focus && r.battle?
                a=r.near.find { |w| w.aggro && !w.down }
                r.tick(DT,post:[a.x,a.y]) if a && a.distance(r.hero)<5.4
              end
              r.tick(DT,0=>true,1=>true,2=>true,heal:[r.hero.hp,r.pet.hp].min<75)
              peak=[r.zoom,peak].max
              break unless r.battle_key
            end
            assert r.event,"#{msg} battle #{r.note}"
            assert_operator peak,:>,1.23
          else flunk msg
          end
          240.times { break if r.event; r.tick(DT) }
          assert_equal :reel,r.event,"#{msg} #{r.note}"
        end
      end
      assert !r.lines.empty?,msg
      if restart
        r.page=r.lines.length-1
        saved=load_copy(r)
        t=Reel.new(saved,id)
        assert_equal [r.n,r.page,r.event,r.pet.id,r.lines], [t.n,t.page,t.event,t.pet.id,t.lines]
      end
      r.complete([vote,c.options.size-1].min.clamp(0,2))
    end
    assert @g.endings.key?(id)
    refute @g.pending.key?(id)
    after=@g.snapshot.reject { |k,_| k==:stories }
    if r.itinerary?
      assert_equal before.values_at(:x,:y,:beacons,:story),after.values_at(:x,:y,:beacons,:story)
      assert_operator @g.training['credits'],:>,0
    else
      assert_equal before,after
    end
  end
  def after_supper
    TIDE_ORDER.each { |k| @g.record[k.to_s]=0 }
  end
  def test_index_people_and_locks
    assert_equal [6,24,15],Stories::TABS.map(&:length)
    assert_equal (1998..2020).to_a,Stories::TABS[1].map { |r| r.year.to_i }.uniq
    assert_equal Stories::ALL.size,Stories::TABS.flatten.size
    assert_empty Stories::ALL.keys & SCRIPT.keys.map(&:to_s)
    keys=Stories::ALL.keys+%w[choice films]+@g.record.keys+SCRIPT.keys.map(&:to_s)
    Stories::ALL.each_value do |r|
      assert r.cues.first.spawn
      assert_operator r.cues.count { |c| !c.options.empty? },:<=,1
      assert_includes Stories::MON.keys,r.star
      r.need.each { |req| assert Stories.need_label(req) }
      r.cues.each do |c|
        assert Stories.who(c.npc)
        assert Stories.who(c.role)
        assert %w[starter partner].include?(c.pet) || Stories::MON.key?(c.pet)
        c.lines.each do |who,words,gate|
          assert Stories.who(who)
          assert words.size.between?(1,95)
          if gate
            k=gate.delete_prefix('!').split('=').first
            assert k.start_with?('met_') || keys.include?(k),k
            refute k.start_with?('met_') if r.tab<2
          end
        end
      end
    end
    assert_raises(RuntimeError) { Reel.new(@g,'twin') }
    assert_raises(RuntimeError) { Reel.new(@g,'fold') }
    assert_equal ['call','supper'],@g.missing(Stories::ALL['twin'])
    assert_empty @g.pending
  end
  def test_challenger_town_restores_an_old_gym_coordinate
    key='return_rift'
    @g.record['home']=0
    act=Stories::ALL.fetch(key).cues.index { |c| c.z==28 }
    old=Azure::City.position(20,360,300)
    @g.pending[key]={'act'=>act,'pick'=>0,'known'=>@g.testimony,'page'=>0,
                     'xy'=>old,'spoken'=>false,'fighting'=>false,'pet'=>@g.pet.id}
    r=Reel.new(load_copy(@g),key)
    assert_equal Azure::City.position(28,360,300),[r.hero.x,r.hero.y]
    assert_equal 28,r.zone
    assert_equal 2,r.street_addresses.size
    assert r.world.walk?(r.hero.x,r.hero.y)
    again=Reel.new(load_copy(r),key)
    assert_equal [r.hero.x,r.hero.y],[again.hero.x,again.hero.y]
  end
  def test_every_story_map_has_a_soundtrack
    assert_equal SETS.keys.sort,SET_MUSIC.keys.sort
    assert_equal 'Copper',SET_MUSIC.fetch(28)
  end
  def test_all_walks_abilities_and_transcript
    after_supper
    @g.record['home']=0
    first=%w[call twin]
    (first+Stories::ALL.keys).uniq.each { |id| play(id,1,true) }
    Stories::THREADS.each_value do |refs|
      refs.each { |key,line| assert Stories.quote(@g,key,line),"#{key}:#{line}" }
    end
    roundtrip=load_copy(@g)
    assert_equal @g.album,roundtrip.album
    before=JSON.generate(@g.endings.fetch('twin'))
    assert_includes before,'有人比我们更怕'
    refute_includes before,'一直没敢问它'
    assert_includes before,'小智。小刚。小光。'
    play('twin',0)
    assert_equal before,JSON.generate(@g.endings.fetch('twin'))
    play('red',2)
    assert_equal 1,@g.endings['red']['pick']
  end
  def test_old_slot_reversed_archive_order_and_revisit
    old=JSON.parse(JSON.generate(@g.snapshot))
    old.delete('stories')
    @g=Run.new(@world,{},old)
    assert_empty @g.endings
    after_supper
    %w[2009 2019 1998 call twin].each { |id| play(id) }
    assert_includes @g.endings['twin']['words'].to_s,'一直没敢问它'
    first=@g.added_testimony(:altar_after)
    @g.begin_event(:altar_after);@g.complete
    play('umbrella')
    refute_equal first,@g.added_testimony(:altar_after)
    assert_equal first,load_copy(@g).added_testimony(:altar_after,true)
  end
  def test_family_letters_are_earned_in_this_save
    after_supper
    assert_equal ['twin'],@g.missing(Stories::ALL.fetch('postmarks'))
    assert_empty @g.added_testimony(:music_after)
    assert_equal [nil,:unverified],Memory.recall(:delia,:lin,{})
    %w[call twin postmarks].each { |id| play(id,0,true) }
    archived=load_copy(@g)
    assert Stories::THREADS['postmarks'].all? { |id,s| Stories.quote(archived,id,s) }
    assert_includes archived.added_testimony(:music_after).first.last,'门牌号'
    assert_equal ['postmarks',:remembers],Memory.recall(:delia,:lin,archived.testimony)
    assert_equal [nil,:unverified],Memory.recall(:alt,:lin,archived.testimony,'postmarks')
  end
  def test_personal_memory_differs_from_player_access
    %i[ash brock dawn chu].each { |p| assert_equal ['2009',:remembers],Memory.recall(:aspect,p,{}) }
    assert_equal [nil,:unverified],Memory.recall(:aspect,:lin,{})
    assert_equal ['landing',:remembers],Memory.recall(:aspect,:lin,{'landing'=>0})
    assert_equal ['1998',:remembers],Memory.recall(:new_mewtwo,:ash,{})
    assert_equal ['returns',:remembers],Memory.recall(:ash,:new_mewtwo,{})
    assert_equal ['1998',:trace],Memory.recall(:ash,:new_mewtwo,{},'1998')
    assert_equal ['returns',:trace],Memory.recall(:boss,:new_mewtwo,{})
    assert_equal ['cage',:remembers],Memory.recall(:boss,:new_mewtwo,{'cage'=>0})
    assert_equal ['2001',:remembers],Memory.recall(:oak,:ash,{})
    assert_equal ['dish',:remembers],Memory.recall(:delia,:rocket_meowth,{})
    [[:aspect,:alt],[:ash,:cave_mewtwo],[:red,:boss],[:molly,:entei],[:latias_ridge,:ash],
      [:zeraora_fula,:ash],[:ash,:ash_white],[:ash,:white_reshiram]].each do |a,b|
      assert_equal [nil,:unverified],Memory.recall(a,b,{})
    end
    assert_equal [nil,:unverified],Memory.recall(:aspect,:ash,{},'1998')
    assert_equal ['1998',:trace],Memory.recall(:ash,:new_mewtwo,{},'2019')
    assert_equal ['red',:remembers],Memory.recall(:red,:game_boss,{})
    refute @g.endings.key?('dish')
  end
  def test_defeat_restart_isolated_and_order_change
    r=Reel.new(@g,'red')
    r.complete(2)
    r.move_party(*r.waypoint)
    r.tick(DT,use:true)
    assert r.battle_key
    assert_equal 'blastoise',r.pet.id
    t=Reel.new(load_copy(r),'red')
    assert_equal 2,t.pick
    refute t.battle_key
    r.hero.hp=0
    r.tick(DT)
    assert_equal 1,r.n
    refute r.battle_key
    assert_equal r.hero.max,r.hero.hp
    t=Reel.new(@g,'1998');t.snapshot
    assert_equal %w[red 1998],load_copy(@g).pending.keys
    assert_equal 'pikachu',@g.pet.id
    refute Run.new(Grid.new(CityTest::MAP)).album['pending'].key?('red')
  end
end
