class HomesTest < Minitest::Test
  include Azure::City
  def setup
    @world=Grid.new(CityTest::MAP)
    @g=Run.new(@world)
    @g.complete while @g.event
  end
  def roundtrip(game)
    Run.new(Grid.new(CityTest::MAP),{},JSON.parse(JSON.generate(game.snapshot)))
  end
  def walk(game,xy)
    assert game.walk_to(*xy),xy.inspect
    420.times do
      break unless game.walking
      game.tick(1.0/30,run:true)
    end
    assert_operator game.hero.at(*xy),:<,0.16
  end
  def test_every_door_in_the_connected_street_graph_and_room
    (LOC.compact+SETS.values).each do |spawn|
      zone=@world.zone(*spawn)
      list=STREETS.fetch(zone,[])
      next if list.empty?
      queue=[spawn];reached={spawn=>true}
      queue.each do |x,y|
        [[x+1,y],[x-1,y],[x,y+1],[x,y-1]].each do |p|
          next if reached[p] || !@world.open?(*p) || !@world.passable_edge?(x,y,*p)
          reached[p]=true;queue<<p
        end
      end
      list.each do |h|
        door=@g.door(h)
        assert reached[@world.nav_anchor(*door)],h.id
        next if zone==19
        @g.move_party(*door)
        assert_equal h,@g.nearest_home
        assert @g.enter_house(h)
        assert_equal @g.world.entry,[@g.hero.x,@g.hero.y]
        @g.world.furniture.each do |_,x,y,w,d|
          refute @g.world.walk?(*@g.world.point(x,y)),h.id
          refute @g.world.walk?(*@g.world.point(x+w/2+0.25,y)),h.id
          refute @g.world.walk?(*@g.world.point(x,y+d/2+0.14)),h.id
          assert @g.world.walk?(*@g.world.point(x+w/2+0.28,y+d/2+0.15)),h.id
        end
        walk(@g,@g.world.evidence);@g.tick(1.0/30,use:true)
        assert_equal [h.title,h.clue],@g.room_text
        @g.finish_room_words
        walk(@g,@g.world.host);@g.tick(1.0/30,use:true)
        assert_equal [h.resident,h.account],@g.room_text
        @g.finish_room_words(h.x.even?)
        assert_equal(h.x.even? ? 2 : 3,@g.visits[h.id])
        walk(@g,@g.world.entry);@g.tick(1.0/30,use:true)
        assert_nil @g.house
        assert_equal door,[@g.hero.x,@g.hero.y]
      end
    end
    assert_equal HOUSES.size,HOUSES.values.map(&:account).uniq.size
  end
  def test_resume_inside_and_cross_witness_memory
    h=HOUSES.fetch('home-0-309-433');@g.move_party(*@g.door(h));@g.enter_house(h)
    walk(@g,@g.world.evidence);@g.room_action;@g.finish_room_words
    copy=roundtrip(@g)
    assert_equal [h,1,@g.hero.x,@g.hero.y], [copy.house,copy.visits[h.id],copy.hero.x,copy.hero.y]
    walk(copy,copy.world.host);copy.room_action;copy.finish_room_words
    assert_nil copy.room_text
    assert_equal 1,copy.visits[h.id]
    copy.room_action;copy.finish_room_words(true);copy.leave_house
    other=HOUSES.fetch('home-0-697-288');copy.move_party(*copy.door(other));copy.enter_house(other)
    walk(copy,copy.world.evidence);copy.room_action;copy.finish_room_words
    walk(copy,copy.world.host);copy.room_action;copy.finish_room_words(false);copy.room_action
    assert_includes copy.room_text.last,'十七秒'
    assert_nil @g.visits[other.id]
  end
  def test_reel_house_uses_its_own_year_and_slot
    r=Reel.new(@g,'ash');r.complete
    h=r.street_addresses.first;r.move_party(*r.door(h));assert_equal h,r.nearest_home
    r.enter_house(h);walk(r,r.world.evidence);r.room_action;r.finish_room_words
    base=roundtrip(r);r2=Reel.new(base,'ash')
    assert_equal [h.id,1,r.hero.x,r.hero.y],[r2.house.id,r2.visits[h.id],r2.hero.x,r2.hero.y]
    assert_empty base.visits
    r2.leave_house;assert_equal r2.door(h),[r2.hero.x,r2.hero.y]
  end
  def test_door_opens_only_on_a_confirmed_target_and_closes_after_return
    require_relative '../expedition/scene'
    target=HOUSES.fetch('home-0-309-433')
    neighbor=HOUSES.fetch('home-0-216-425')
    scene=Azure::Scene.allocate
    scene.instance_variable_set(:@game,@g)
    scene.instance_variable_set(:@clock,1.0)
    scene.define_singleton_method(:reel?) { false }
    scene.define_singleton_method(:field_input) { |_| }
    scene.define_singleton_method(:tap) { |key| @key==key }
    scene.define_singleton_method(:persist) { @saved_inside=game.house }
    @g.move_party(*@g.door(neighbor))
    scene.play(1.0/30)
    assert_equal 0,scene.door_opening(neighbor)
    @g.move_party(*@g.door(target))
    scene.instance_variable_set(:@click,[:home_door,neighbor.id])
    scene.play(1.0/30)
    assert_nil scene.entering_home
    scene.instance_variable_set(:@click,[:home_door,target.id])
    scene.play(1.0/30)
    assert_equal target,scene.entering_home
    scene.instance_variable_set(:@clock,1.17)
    scene.play(1.0/30)
    assert_in_delta 2,scene.door_opening(target),0.02
    assert_equal 0,scene.door_opening(neighbor)
    assert_nil @g.house
    scene.instance_variable_set(:@clock,1.36)
    scene.play(1.0/30)
    assert_equal target,@g.house
    assert_equal target,scene.instance_variable_get(:@saved_inside)
    @g.leave_house
    scene.instance_variable_set(:@click,nil)
    scene.play(1.0/30)
    assert_equal 0,scene.door_opening(target)
  end

  def test_lapis_flower_bench_and_wind_ridge_rail_have_walkable_sides
    foot=lambda do |z,x,y|
      ox,oy=Azure::City.origin(z);scale=Azure::City.scale(z).to_f
      @world.walk?(ox+x/scale,oy+y/scale)
    end
    assert foot.call(6,202,246)
    refute foot.call(6,202,257)
    assert foot.call(6,202,268)
    assert foot.call(16,475,273)
    refute foot.call(16,475,285)
    # A sagging rope is one ribbon plus its real uprights and caps.
    _,ink=Scenery.rope([[430,272,286,4],[445,280,285,0],[460,275,284,3]])
    assert_equal 5,ink.size
    assert_equal [445,279.5],ink.first[1]
  end

  def test_station_collision_boundaries
    ox,oy=Azure::City.origin(0)
    road=lambda { |px,py| @world.walk?(ox+px/10.0,oy+py/10.0) }
    refute road.call(532,292)
    assert road.call(532,317)
    refute road.call(529,251)
    assert road.call(532,266)
    refute road.call(429,429)
    assert road.call(434,440)
  end
end
