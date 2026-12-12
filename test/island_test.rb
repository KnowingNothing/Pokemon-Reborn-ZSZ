# Headless regression tests use the exact topology baked into the game.
require 'minitest/autorun'
require 'tmpdir'
%w[catalog world sim journey battle field_light attention].each { |n| require_relative "../expedition/#{n}" }

class IslandTest < Minitest::Test
  WORLD=Azure::World.new(ARGV.shift)
  DT=1.0/60

  def test_guild_walls_and_tent_match_their_visible_width
    refute WORLD.walk?(161.45,109.8)
    refute WORLD.walk?(151.95,109.9)
    assert WORLD.walk?(160,110.85)
    assert WORLD.walk?(151.5,110.65)
    refute WORLD.walk_segment?(158.0,109.9,162.0,109.9)
    assert_operator WORLD.reach(158.0,109.9,1,0,4),:<,1.0
    assert_equal [160,111],WORLD.nearest(160,111)
  end

  def test_field_scale_uses_the_current_trainers_head_and_one_transform_across_views
    require_relative '../expedition/illustration'
    require_relative '../expedition/field_framing'
    view=Azure::Canvas.allocate
    row={'unit'=>1.65,'standing'=>[2.4,1.8],'envelope'=>[2.6,2.1],'side'=>2.2,
         'head_fit'=>{'boy'=>1.0,'girl'=>0.86}}
    view.instance_variable_set(:@statures,{'vaporeon'=>row,'arceus'=>row.merge('unit'=>4.8,'head_fit'=>{})})
    %w[girl boy girl].each do |who|
      view.instance_variable_set(:@size_reference,who)
      fit=row['head_fit'].fetch(who)
      [37.0,59.0,81.42].each do |lens|
        assert_in_delta 1.65*fit*lens,view.field_height('vaporeon',false,lens)
        assert_in_delta 4.8*lens,view.field_height('arceus',false,lens)
      end
      assert_in_delta 2.4*fit,view.standing_extent('vaporeon').first
      assert_in_delta 2.1*fit,view.field_envelope('vaporeon').last
    end
  end

  def test_a_real_greeting_hit_and_command_trigger_separate_transient_responses
    g=Azure::Game.new(WORLD)
    a=g.pet; b=Azure::Actor.new('cyndaquil',a.x,a.y,90,:wild)
    assert_equal 0.0,a.expression(:joy,0.2)
    a.pose!(:greet,0,1)
    assert_equal 0.0,a.expression(:joy,0.3) # a cancelled reach never touched
    g.greet_partner(1.0)
    240.times { g.tick(DT,{}); break if g.in_sync }
    assert g.in_sync
    assert_operator a.expression(:joy,g.time+0.18),:>,0.9
    assert_equal 0.0,b.expression(:joy,g.time+0.18)
    g.damage(b,4); assert_operator b.expression(:alarm,g.time+0.13),:>,0.98
    assert_equal 0.0,a.expression(:alarm,g.time+0.13)
    assert g.skill(1)
    assert_operator a.expression(:effort,g.time+0.1),:>,0.99
    release=g.windups.first.fetch(:at) # the answered greeting shortens this windup
    a.pose!(:beam,release,0.32,0.5,1)
    assert_operator a.expression(:effort,release+0.015),:>,0.99
    before=a.expression(:effort,g.time+0.8)
    a.express(:effort,g.time+0.8)
    assert_in_delta before,a.expression(:effort,g.time+0.8)
    [:effort,:alarm,:joy].each { |kind| assert_equal 0.0,a.expression(kind,g.time+4) }
    a.clear_expression
    assert_equal 0.0,a.expression(:joy,g.time+0.18)
  end

  def test_large_pokemon_clicks_only_opaque_pixels_of_the_current_cel
    require_relative '../expedition/canvas'
    view=Azure::Canvas.allocate
    rect=Struct.new(:x,:y,:width,:height).new(10,4,5,5)
    ink=Struct.new(:alpha)
    bitmap=Object.new
    bitmap.define_singleton_method(:get_pixel) { |x,y| ink.new(x==12 && y==6 ? 255 : 0) }
    size=Azure::PIXELS*2
    sprite=Struct.new(:src_rect,:x,:y,:zoom_x,:zoom_y,:ox,:oy,:bitmap).new(rect,0,0,size,size,0,0,bitmap)
    view.instance_variable_set(:@hit_depth,{})
    view.instance_variable_set(:@buttons,[[:street,0,0,10,10],[:giant,0,0,10,10,sprite]])
    assert_equal :giant,view.click(5,5)
    assert_equal :street,view.click(1,1)
    assert_nil view.click(11,5)
  end

  def test_floor_space_and_silhouette_fit_in_a_lane_room_and_sanctuary
    require_relative '../expedition/illustration'
    require_relative '../expedition/field_framing'
    require_relative '../expedition/city/topology'
    grid=Azure::World.allocate
    rows=Array.new(30) { |y| y<14 ? '1'*12+'00'+'1'*16 : '0'*30 }
    grid.instance_variable_set(:@solid,rows)
    grid.instance_variable_set(:@width,30);grid.instance_variable_set(:@height,30)
    assert_operator grid.floor_space(12,8),:<,0.2
    assert_equal 1.0,grid.floor_space(12,20)
    assert_in_delta grid.floor_space(12,14-0.0001),grid.floor_space(12,14+0.0001),0.0001
    assert_equal 0.0,grid.floor_space(-2,-2)

    view=Azure::Canvas.allocate
    view.instance_variable_set(:@size_reference,'boy')
    dims={'pikachu'=>[2.45,1.84],'lapras'=>[13.69,13.34],'arceus'=>[17.12,17.48]}
    view.instance_variable_set(:@statures,dims.transform_values { |d| {'envelope'=>d,'standing'=>d,'unit'=>1.0,'side'=>d[0],'head_fit'=>{}} })
    game=Struct.new(:world,:zone,:city?,:house).new(grid,0,false,nil)
    view.instance_variable_set(:@g,game)
    lane=view.field_fit('lapras',12,8); clearing=view.field_fit('lapras',12,20)
    assert_operator lane,:<,clearing
    assert_equal 1.0,view.field_fit('pikachu',12,8)
    game.zone=13;game[2]=true
    floor=Object.new
    def floor.floor_space(_x,_y); 1.0; end
    game.world=floor
    x,y=Azure::City::LOC.fetch(13)
    room=view.field_fit('lapras',x,y)
    assert_operator room*13.34,:<=,4.0
    assert_operator room,:<,clearing
    game.zone=18;x,y=Azure::City::POINT.fetch(:verdict)
    royal=view.field_fit('arceus',x,y,:altar)
    assert_operator royal*17.48,:<=,8.0
    assert_operator royal*17.48,:>,7.0
    assert_operator view.field_fit('arceus',x,Azure::City.origin(18)[1]+5,:altar),:<,royal
  end

  def test_live_figures_turn_through_diagonals_and_blend_interrupted_actions
    require_relative '../expedition/field_mesh'
    [true,false].each do |human|
      motion=Azure::MeshMotion.new(human)
      motion.update(1.0,0,:idle,0.3,false)
      motion.update(1+DT,Math::PI/4,:walk,0.16,false)
      assert_operator motion.yaw,:>,0
      assert_operator motion.yaw,:<,Math::PI/4
      9.times { |i| motion.update(1+(i+2)*DT,Math::PI/4,:walk,0.2+i*0.03,false) }
      turn=motion.yaw
      samples=motion.update(1+11*DT,-Math::PI,human ? :toss : :strike,0.04,false)
      mixed=motion.update(1+12*DT,-Math::PI,:hurt,0.16,false)
      [samples,mixed].each do |row|
        assert_operator row[0],:<=,8
        assert_in_delta 1.0,row.drop(1).each_slice(2).sum(&:last),0.0001
      end
      assert_operator (motion.yaw-turn).abs,:<,0.8
    end
    @g.pet.face(1,-1)
    g=@g.shape(@g.pet,nil,1)
    assert_in_delta Math.sqrt(0.5),g[:ux],0.00001
    assert_in_delta -Math.sqrt(0.5),g[:uy],0.00001
  end

  def test_large_follower_makes_room_and_respects_manual_orders
    stand(164,104)
    tick(90,follow_gap:2.6)
    assert_in_delta 2.6,@g.pet.distance(@g.hero),0.2
    assert WORLD.walk?(@g.pet.x,@g.pet.y)
    assert @g.order(165,104)
    tick(90,follow_gap:2.6)
    assert_in_delta 165,@g.pet.x,0.03
  end

  def test_gaze_leads_the_neck_and_a_windup_interrupts_a_glance
    gaze=Azure::Attention.new(:hero)
    # A view ray ends at the near edge of a visible object.
    open_floor=Object.new
    def open_floor.reach(x,y,dx,dy,length); length; end
    partner=Azure::Attention::Target.new(:partner,1,0,0.33,4,4,true)
    self_image=Azure::Attention::Target.new(:hero,0.4,0,1.5,20,4,false)
    tick=lambda { |frame,cue,subjects| gaze.tick(frame*DT,cue,0,0,1.5,0,subjects,open_floor) }
    4.times { |i| tick.call(i,0,[partner,self_image]) }
    assert_equal :partner,gaze.key
    assert_operator gaze.eyes_x,:>,gaze.head_x+0.28
    assert_operator gaze.eyes_y,:>,0.5
    foe=Azure::Attention::Target.new(:windup,-2,0,3.8,19,8,false)
    5.upto(45) { |i| tick.call(i,1,[partner,foe]) }
    assert_equal :windup,gaze.key
    assert_operator gaze.head_x,:<,-0.92
    assert_operator gaze.head_y,:<,-0.88
    # The observer never writes to the combat actor or its aim.
    assert_equal [0,1],@g.hero.forward
  end

  def test_occluded_and_familiar_landmarks_release_attention
    floor=Object.new
    def floor.reach(x,y,dx,dy,length); dx<0 ? 0 : length; end
    gaze=Azure::Attention.new(:visitor)
    wall=Azure::Attention::Target.new(:behind_wall,-2,0,1,17,8,false)
    unseen=Azure::Attention::Target.new(:behind,0,-3,1,10,4,true)
    box=Azure::Attention::Target.new(:chest,2,0,0.4,8,4,true)
    targets=[wall,unseen,box]
    50.times { |i| gaze.tick(i*DT,0,0,0,1.5,0,targets,floor) }
    assert_equal :chest,gaze.key
    50.upto(130) { |i| gaze.tick(i*DT,0,0,0,1.5,0,targets,floor) }
    assert_nil gaze.key
    131.upto(255) { |i| gaze.tick(i*DT,0,0,0,1.5,0,[],floor) }
    gaze.tick(4.5,1,0,0,1.5,0,targets,floor)
    assert_equal :chest,gaze.key
    closures=300.times.map { |i| gaze.tick(4.5+i*DT,1,0,0,1.5,0,[],floor).blink }
    assert_operator closures.max,:>,0.8
    assert_operator closures.count { |v| v>0 },:<,24
    # A speaker can call from a doorway on a solid tile.
    caller=Azure::Attention::Target.new(:speaker,-2,0,1.5,15,8,false,true)
    gaze.tick(10,2,0,0,1.5,0,[caller],floor)
    assert_equal :speaker,gaze.key
  end

  def test_painted_ground_light_interpolates_and_clamps_at_map_edges
    rgb=[240,0,0, 0,200,0, 0,0,160, 80,40,120]
    light=Azure::GroundLight.new('island'=>[2,2,[rgb.pack('C*')].pack('m0')])
    assert_equal [240,0,0],light.sample('island',-0.4,0.21)
    assert_equal [80,40,120],light.sample('island',1.2,1.2)
    assert_equal [80,60,70],light.sample('island',0.5,0.5)
    assert_raises(RuntimeError) { Azure::GroundLight.new('island'=>[3,2,[rgb.pack('C*')].pack('m0')]) }
  end

  def setup
    @g=Azure::Game.new(WORLD)
    @w=@g.wild.first
  end
  def tick(count,keys={})
    count.times { @g.tick(DT,keys) }
  end
  def stand(x,y)
    @g.hero.x,@g.hero.y=x.to_f,y.to_f
    @g.together
    @g.refresh
    @g.reset_camera
  end

  def test_connected_mainland_and_full_roster
    queue=[WORLD.places[0]]
    seen={queue.first=>true}
    queue.each do |x,y|
      [[x-1,y],[x+1,y],[x,y-1],[x,y+1]].each do |p|
        next if seen[p] || !WORLD.open?(*p)
        seen[p]=true
        queue<<p
      end
    end
    assert_equal [320,224],[WORLD.width,WORLD.height]
    assert_operator seen.size,:>,36_000
    WORLD.places.each { |p| assert seen[p],p.inspect }
    WORLD.nests.each { |x,y,_| assert seen[[x,y]],"inaccessible spawn: #{x},#{y}" }
    WORLD.props.each do |x,y,i|
      next if i<8
      assert [[x-1,y],[x+1,y],[x,y-1],[x,y+1]].any? { |p| seen[p] }, "isolated landmark #{i}"
    end
    ids=@g.bag.keys+@g.wild.map(&:id)+Azure::LEGENDS.values+['mew']
    assert_equal Azure::ISLAND_SPECIES.keys.sort,ids.uniq.sort
  end

  def test_separate_movement_and_obstacle_avoidance
    tick(10,walk:[0,1],steer:[1,0])
    assert_operator @g.hero.y,:>,112.5
    assert_operator @g.pet.x,:>,162.0
    tick(60,walk:[-1,0],recall:true)
    tick(120)
    assert_operator @g.pet.distance(@g.hero),:<,1.2
    stand(160,112)
    tick(100,walk:[0,-1],dodge:true)
    assert_operator @g.hero.y,:>,110.5
    assert WORLD.walk?(@g.hero.x,@g.hero.y)
    # The resupply beacon is a physical obstacle. Navigate around it.
    stand(155,112)
    @g.pet.x=159.0
    tick(150)
    assert_operator @g.hero.distance(@g.pet),:<,1.12
  end

  def test_aim_is_fixed_during_windup_and_player_can_evade
    stand(169,112)
    75.times { tick(1); break if @w.cast }
    refute_nil @w.cast
    old=@w.cast.dup
    tick(1,walk:[0,1],steer:[0,1],dodge:true)
    assert_equal old,@w.cast
    refute @g.contains?(old,@g.hero)
    refute @g.contains?(old,@g.pet)
    tick(56)
    assert_equal [120,104],[@g.hero.hp,@g.pet.hp]
    assert_operator @g.zoom,:>,1.35
    assert_equal false,@g.travel(0)
  end

  def test_async_standing_orders
    stand(158,112)
    assert @g.order(155,112)
    tick(84)
    assert_equal [155,112],@g.post
    assert_in_delta 155,@g.pet.x,0.04
    refute @g.order(157,112) # beacon
    tick(23,walk:[0,1],0=>true)
    assert_operator @g.hero.y,:>,113.0
    assert_in_delta 155,@g.pet.x,0.04
    assert_operator @g.cooldown(0),:>,0
    tick(1,recall:true)
    tick(54)
    assert_nil @g.post
    assert_operator @g.hero.distance(@g.pet),:<,1.15
  end

  def test_gait_carries_the_planted_leg_across_speed_changes
    actor=@g.hero
    actor.footprint!(0.64,1.0,DT,false)
    _,_,_,walk=actor.atlas_pose(1.0)
    actor.footprint!(0.10,1.0+DT,DT,true)
    tag,_,_,run=actor.atlas_pose(1.0+DT)
    assert_equal :run,tag
    assert_in_delta walk+0.10/3.03,run,0.0001
    assert_equal :idle,actor.atlas_pose(1.2).first
    assert_in_delta Azure::Motion::REACH_POSE,Azure::Motion.greeting_phase(Azure::Motion::GREET_TOUCH/Azure::Motion::GREET_SECONDS),0.0001
  end

  def test_half_turn_passes_through_a_quarter_view_without_redirecting_combat
    actor=@g.pet
    actor.face(-1,0)
    actor.footprint!(0.09,1.0,DT)
    actor.face(1,0)
    actor.footprint!(0.08,1.0+DT,DT)
    assert_equal 0,actor.atlas_pose(1.04)[2]
    assert_equal [1,0],actor.forward
    assert_equal 2,actor.atlas_pose(1.11)[2]
    actor.pose!(:strike,1.04,0.24)
    assert_equal 2,actor.atlas_pose(1.05)[2]
  end

  def test_skill_and_trainer_item_in_same_tick
    stand(169,112)
    @g.pet.hp=44
    tick(1,0=>true,heal:true)
    assert_equal 96,@g.pet.hp
    assert_equal 5,@g.potions
    assert_equal @w.max,@w.hp
    assert_equal :mend,@g.hero.atlas_pose(@g.time).first
    assert_equal :strike,@g.pet.atlas_pose(@g.time).first
    assert_operator @g.cooldown(0),:>,0.7
    assert_equal 0,@g.cooldown(1)
    tick(1,1=>true)
    assert_operator @g.cooldown(1),:>,3.4
    tick(10)
    assert_operator @w.hp,:<,@w.max
    assert @g.swap('mudkip')
    assert_empty @g.windups
    assert_equal 0,@g.cooldown(1)
    tick(43)
    assert @g.swap('pikachu')
    assert_operator @g.cooldown(1),:>,2.0
  end

  def test_equal_height_partner_steps_aside_to_greet
    assert @g.greet_partner(1.75)
    spot=@g.greeting.fetch(:place)
    assert @g.world.walk?(*spot)
    100.times { tick(1); break if @g.greeting && @g.greeting[:contact] }
    assert @g.greeting[:contact]
    assert_in_delta 1.75,@g.hero.distance(@g.pet),0.16
    tick(55)
    assert_equal 'pikachu',@g.in_sync
  end

  def test_partner_greeting_follows_contact_and_has_one_combat_effect
    assert @g.greet_partner
    tick(2)
    assert_equal :greet,@g.hero.atlas_pose(@g.time).first
    assert_equal :greet,@g.pet.atlas_pose(@g.time).first
    assert_nil @g.in_sync
    tick(32)
    assert_equal 'pikachu',@g.in_sync
    assert @g.fx.any? { |e| e[:kind]==:bond }
    tick(38)
    tick(1,2=>true)
    assert_nil @g.in_sync
    move=@g.windups.first
    assert_operator move[:at]-@g.time,:<,Azure::Motion::WINDUP[2]
    @g.land(0)
    assert_empty @g.windups
    tick(40)
    assert_empty @g.ground
  end

  def test_skill_misses_an_opponent_who_has_left_the_showing_area
    stand(169,112)
    tick(1,1=>true)
    area=@g.windups.first.fetch(:shape)
    @w.x,@w.y=@w.x,@w.y+6
    refute @g.contains?(area,@w)
    tick(17)
    assert_equal @w.max,@w.hp
    assert @g.ground.any? { |g| g[:type]==:electric }
  end

  def test_trainer_can_move_while_partner_plants_and_dodge_cancels_the_cast
    stand(169,112)
    tick(1,2=>true)
    x,y=@g.pet.x,@g.pet.y
    hero_y=@g.hero.y
    tick(5,walk:[0,1],steer:[1,0])
    assert_equal [x,y],[@g.pet.x,@g.pet.y]
    assert_operator @g.hero.y,:>,hero_y
    tick(1,dodge:true,walk:[0,1])
    assert_empty @g.windups
    tick(22)
    refute @g.ground.any? { |g| g[:team]==:party }
  end

  def test_capture_counts_a_victory_once
    stand(169,112)
    refute @g.capture
    @g.damage(@w,@w.max)
    assert_equal 24,@g.xp
    assert @g.capture
    assert @g.bag.key?('eevee')
    assert_equal 24,@g.xp
    assert_equal 7,@g.balls
    tick(110)
    refute @g.capture
    assert_operator @g.zoom,:<,1.02
  end

  def test_water_fire_grass_ice_and_electric
    x,y=@w.home
    hp=@w.hp
    @g.deposit(:grass,:party,x,y,1,5)
    @g.deposit(:fire,:party,x,y,1,5)
    assert_operator @g.ground.last[:rad],:>,1
    @g.pulse
    assert_operator @w.hp,:<,hp-9
    @g.deposit(:water,:party,x,y,1,5)
    refute @g.ground.any? { |s| s[:type]==:fire }
    assert_operator @g.speed(@w),:<,1
    @g.deposit(:electric,:party,x,y,1,5)
    assert_operator @w.stun,:>,@g.time
    @g.deposit(:water,:party,x,y,1,5)
    @g.deposit(:ice,:party,x,y,1,5)
    assert_operator @w.stun,:>,@g.time+1.25
    assert_equal 0,@g.speed(@w)
    @g.hero.hp=77
    @g.deposit(:grass,:party,@g.hero.x,@g.hero.y,1,2)
    tick(60)
    assert_operator @g.hero.hp,:>,77
    tick(350)
    assert_empty @g.ground
  end

  def test_beam_stopped_by_beacon_and_splits_respect_cover
    stand(159,112)
    @w.x,@w.y=155,112
    refute WORLD.sight?(@g.pet.x,@g.pet.y,@w)
    area=@g.shape(@g.pet,@w,1)
    assert_operator area[:len],:<,3
    refute @g.contains?(area,@w)
    @g.deposit(:fire,:party,158,112,5,2)
    @g.pulse
    assert_equal @w.max,@w.hp
  end

  def test_labyrinth_and_persistent_scarf
    x,y=WORLD.scarf
    stand(x,y+5)
    assert WORLD.in_maze?(@g.hero)
    tick(53)
    attackers=@g.near.select(&:aggro)
    assert_operator attackers.size,:>=,2
    assert_operator attackers.map(&:ready).uniq.size,:>=,2
    # Clear the room using ordinary skills and healing.
    600.times do
      @g.tick(DT,2=>true,1=>true,0=>true,heal:[@g.pet.hp,@g.hero.hp].min<=72)
      break unless @g.battle?
    end
    refute @g.battle?
    assert WORLD.in_maze?(@g.hero)
    stand(x,y+1)
    tick(1,use:true)
    assert @g.scarf?
    tick(1,dodge:true)
    assert_in_delta 1.25,@g.dodge_at-@g.time,1e-6
    copy=Azure::Game.new(WORLD,{},JSON.parse(JSON.generate(@g.snapshot)))
    assert copy.scarf?
  end

  def test_all_six_orders_of_trials_and_lighthouse
    [2,3,4].permutation.each do |order|
      @g=Azure::Game.new(WORLD)
      refute @g.travel(order.first)
      order.each do |i|
        stand(*WORLD.places[i])
        tick(1)
        assert @g.travel(i)
        @g.swap(i==3 ? 'cyndaquil' : 'mudkip')
        @g.hero.y-=1
        tick(1,use:true)
        assert @g.battle?
        1800.times do
          @g.tick(1.0/30,2=>true,1=>true,0=>true,heal:[@g.pet.hp,@g.hero.hp].min<=68)
          break unless @g.battle?
        end
        assert @g.bag.key?(Azure::LEGENDS[i]),order.inspect
      end
      assert_equal order,@g.flags
      assert_equal 5,@g.pin
      stand(*WORLD.places[5])
      @g.hero.y-=1
      tick(1,use:true)
      assert @g.bag.key?('mew')
      assert_nil @g.pin
    end
  end

  def test_faint_and_atomic_progress
    stand(*WORLD.places[2])
    @g.pet.hp=0
    tick(1)
    assert_equal WORLD.places[0],[@g.hero.x,@g.hero.y]
    assert_equal @g.pet.max,@g.pet.hp
    assert_includes @g.beacons,2
    Dir.mktmpdir do |tmp|
      store=Azure::Save.new(tmp)
      assert_nil store.read
      store.write(@g.snapshot)
      fresh=Azure::Game.new(WORLD,{},store.read)
      assert_equal @g.snapshot,fresh.snapshot
      assert_equal ['AzureIsland.json'],Dir.children(tmp)
      store.write({v:77})
      assert_raises(RuntimeError) { store.read }
    end
  end
end

require_relative 'partner_progress_test'
