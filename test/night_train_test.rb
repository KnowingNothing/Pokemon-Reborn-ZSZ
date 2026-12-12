class NightTrainTest < Minitest::Test
  include Azure::City
  def setup
    @world=Grid.new(CityTest::MAP)
    @g=Run.new(@world)
  end
  def copy(game=@g)
    Run.new(@world,{},JSON.parse(JSON.generate(game.snapshot)))
  end
  def choose(scene,pick=0)
    @g.begin_event(scene)
    @g.complete(pick)
  end
  def test_all_adoptions_and_named_branches_survive_reload
    assert_equal 47,CUTS.values.sum { |cut| cut['shots'].count { |s| s['who'] } }
    assert_equal :night_message,@g.event
    %w[bulbasaur cyndaquil mudkip pikachu].each_with_index do |mon,i|
      @g=Run.new(@world);choose(:night_message,i%2)
      lines=Azure::City.lines(:train,@g.record).map { |l| l.last['cue'] }
      assert_equal i.odd?,lines.include?('cheeks')
      choose(:train,i%2);choose(:hall,i);choose(:ledger,i%2)
      assert_equal ['pikachu',mon].uniq.sort,@g.bag.keys.sort
      assert_equal 6,@g.training_level(mon)
      flags=copy.snapshot[:story][:flags]
      assert_equal [i.even? ? 'serious' : 'playful',i.even? ? 'flipped' : 'knocked',mon,i.even? ? 'league' : 'aster'],
                   flags.values_at('intro_tone','ticket_clue','adoption','ledger_choice')
    end
  end
  def test_previous_city_saves_keep_their_party_and_ticket_choice
    choose(:train,1);choose(:hall,1)
    old=JSON.parse(JSON.generate(@g.snapshot))
    old['story'].delete('script_version');old['story'].delete('flags')
    old['story']['record'].delete('night_message')
    old['story']['record']['hall']=2
    %w[bulbasaur cyndaquil mudkip].each { |id| old['bag'][id]=104 }
    old['story'].merge!('step'=>'case','event'=>'case','page'=>0)
    loaded=Run.new(@world,{},old)
    assert_equal :case,loaded.event
    assert_equal old['bag'].keys.sort,loaded.bag.keys.sort
    assert_equal({'adoption'=>'cyndaquil','ticket_clue'=>'knocked'},loaded.snapshot[:story][:flags])
  end
  def test_capture_threshold_status_quick_ball_and_single_award
    @g.complete while @g.event
    w=@g.wild.find { |a| a.id=='eevee' }
    @g.move_party(*w.home);w.hp=(w.max*0.7).ceil
    refute @g.recruitable(w)
    w.stun=@g.time+2;assert @g.recruitable(w)
    @g.pack['stock']['ultra']=1
    assert @g.bind_item('ultra')
    @g.damage(w,w.hp);ordinary=@g.balls;points=@g.training['credits']
    assert @g.capture
    assert_equal ordinary,@g.balls
    assert_equal 0,@g.count_item('ultra')
    assert_equal points,@g.training['credits']
    assert @g.fx.any? { |e| e[:kind]==:capture && e[:success] }
    assert copy.bag.key?('eevee')
    refute @g.capture
  end
  def test_stone_refusal_equipment_and_level_twelve
    choose(:hall,1);choose(:volt)
    opt=@g.evolution_options('pikachu').find { |v| v.first==:stay }
    assert @g.develop('pikachu',opt)
    assert_equal 'lightball',@g.partner_record('pikachu')['held']
    assert_equal 1,@g.count_item('thunder')
    assert_equal 0,@g.count_item('lightball')
    assert @g.equip_item('pikachu',nil)
    assert_equal 1,@g.count_item('lightball')
    @g.train('cyndaquil')['xp']=11*24
    option=@g.evolution_options('cyndaquil').first
    assert @g.evolution_rule('cyndaquil',option).first
    before=@g.max_hp('cyndaquil')
    assert @g.develop('cyndaquil',option)
    assert_equal (before*1.25).round,@g.max_hp('quilava')
    assert_equal '火焰轮',@g.move_for('quilava',0)[1]
    assert_equal 'quilava',copy.pet.id
  end
  def test_double_battle_support_and_resolved_gym_moves
    @g.complete while @g.event
    @g.move_party(*@g.location(:factory));@g.contest(:factory)
    assert_equal 'voltorb',@g.ally.id
    @g.instance_variable_set(:@time,7.99);@g.battle_tick(0.01)
    refute @g.squad.any? { |a| a.stun>@g.time }
    @g.instance_variable_set(:@time,8);@g.battle_tick(0.01)
    assert @g.squad.all? { |a| a.stun>@g.time }
    @g.settle(false);@g.move_party(*@g.location(:gym));@g.contest(:gym)
    assert @g.skill(0);assert_equal 0,@g.gym_lights
    @g.clear_actions
    3.times { @g.resolve(@g.pet,@g.shape(@g.pet,nil,0)) }
    assert_equal 1,@g.gym_lights
  end
end
