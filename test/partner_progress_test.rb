class PartnerProgressTest < Minitest::Test
  def setup
    @g=Azure::Game.new(IslandTest::WORLD)
  end
  def test_training_stones_permanent_evolution_and_old_save
    @g.train_battle; @g.train_battle
    option=@g.evolution_options('pikachu').find { |o| o[1]=='raichu' }
    assert @g.develop('pikachu',option)
    assert_equal 'raichu',@g.pet.id
    refute @g.bag.key?('pikachu')
    copy=Azure::Game.new(@g.world,{},JSON.parse(JSON.generate(@g.snapshot)))
    assert_equal ['raichu',5,0],[copy.pet.id,copy.training_level('raichu'),copy.training['credits']]
    legacy=JSON.parse(JSON.generate(Azure::Game.new(@g.world).snapshot));legacy.delete('training')
    assert_equal 1,Azure::Game.new(@g.world,{},legacy).training_level('pikachu')
  end
  def test_every_permanent_branch_consumes_the_right_research_and_preserves_hp
    Azure::Evolution::ROUTES.each do |from,branches|
      branches.each do |to,rule|
        g=Azure::Game.new(IslandTest::WORLD);g.recruit(from)
        g.bag.delete(to);g.training['credits']=8
        g.train(from).merge!('xp'=>2400,'bond'=>4,'steps'=>1000,'next_step_level'=>true,
                             'fairy'=>true,'sex'=>'male','claw'=>true,'claw_level'=>true)
        hp=g.heart(from);option=g.evolution_options(from).find { |o| o[1]==to }
        Time.stub(:now,Time.local(2026,12,1,rule=='nightfriend' ? 22 : 10)) do
          assert g.develop(from,option),[from,to,rule].inspect
        end
        assert_equal [true,false,hp],[g.bag.key?(to),g.bag.key?(from),g.heart(to)]
        refute g.develop(from,option)
      end
    end
  end
  def test_all_mega_stones_need_a_key_and_allow_one_use_during_a_fight
    Azure::Evolution::BATTLE.each do |id,choices|
      choices.reject { |form,_| form=='greninja_ash' }.each do |form,_|
        g=Azure::Game.new(IslandTest::WORLD);g.recruit(id);g.swap(id) unless g.pet.id==id
        g.training['credits']=4;opt=g.evolution_options(id).find { |o| o[1]==form }
        refute g.develop(id,opt)
        g.flags<<2;assert g.develop(id,opt)
        assert_equal 1,g.training['credits']
        refute g.change_form
        target=Azure::Actor.new('eevee',g.pet.x+2,g.pet.y,100,:wild);target.aggro=true;g.near<<target
        assert g.change_form;assert_equal form,g.pet.field_species
        refute g.change_form
      end
    end
  end
  def test_walking_evolution_and_temporary_forms
    @g.recruit('pawmo');@g.swap('pawmo')
    rule=@g.evolution_options('pawmo').first
    @g.record_walk(1000);refute @g.develop('pawmo',rule)
    @g.train_battle;assert @g.develop('pawmo',rule)
    @g.recruit('greninja');@g.tick(1);@g.swap('greninja')
    @g.train('greninja')['bond']=3
    opts=@g.evolution_options('greninja');bond=opts.find { |o| o[1]=='greninja_ash' }
    assert @g.develop('greninja',bond);refute @g.change_form
    wild=Azure::Actor.new('eevee',@g.pet.x,@g.pet.y,1,:wild)
    wild.aggro=true;@g.near<<wild
    @g.resolve(@g.pet,@g.shape(@g.pet,wild,0));assert_equal 'greninja_ash',@g.pet.field_species
    100.times { @g.tick(1.0/60) };assert_equal 'greninja',@g.pet.field_species
    @g.flags<<2; 3.times { @g.train_battle };mega=opts.find { |o| o[1]=='greninja_mega' }
    assert @g.develop('greninja',mega);refute @g.change_form
    wild.down=nil;wild.aggro=true;wild.hp=1;@g.near<<wild
    assert @g.change_form;refute @g.change_form;assert_equal 'greninja_mega',@g.pet.field_species
  end
end

%w[city/topology city/chapters city/run city/contests].each { |f| require_relative '../expedition/'+f }
class IslandHomesTest < Minitest::Test
  def test_all_island_buildings_have_a_return_door_and_persistent_witness
    game=Azure::City::IslandRun.new(IslandTest::WORLD)
    Azure::City::ISLAND_HOMES.each_value do |home|
      door=game.door(home)
      game.move_party(*door)
      assert_equal home,game.nearest_home
      assert game.enter_house(home)
      game.move_party(*game.world.evidence);game.tick(0.02,use:true);assert_equal home.clue,game.room_text.last;game.finish_room_words
      game.move_party(*game.world.host);game.tick(0.02,use:true);assert_equal home.account,game.room_text.last;game.finish_room_words(true)
      game=Azure::City::IslandRun.new(IslandTest::WORLD,{},JSON.parse(JSON.generate(game.snapshot)))
      assert_equal [home.id,2],[game.house.id,game.visits[home.id]]
      game.move_party(*game.world.entry);game.tick(0.02,use:true)
      assert_equal door,[game.hero.x,game.hero.y]
    end
  end
end
