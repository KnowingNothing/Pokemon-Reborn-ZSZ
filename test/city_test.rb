# Use the same streets, collisions, wild encounters and scripts as the native build.
require 'minitest/autorun'
require 'tmpdir'
%w[catalog world sim journey battle city/topology city/chapters city/run city/contests].each do |n|
  require_relative "../expedition/#{n}"
end

class CityTest < Minitest::Test
  include Azure::City
  MAP=ARGV.shift
  DT=1.0/30
  def setup
    @w=Grid.new(MAP)
    @g=Run.new(@w)
  end
  def tick(keys={})
    @g.tick(DT,keys)
  end
  def reload_game
    previous=@g.snapshot
    @g=Run.new(@w,{},JSON.parse(JSON.generate(previous)))
    assert_equal previous,@g.snapshot unless previous[:story][:battle]
  end
  def fight
    key=@g.battle_key
    peak=1.0
    2100.times do |i|
      if i%24==10 && !@g.focus && @g.battle?
        # A signal mast may be between the partner and a wild opponent.
        # Use the player's move order to come around its side.
        other=@g.near.find { |w| w.aggro && !w.down }
        tick(post:[other.x,other.y]) if other && other.distance(@g.hero)<5.2
      end
      tick(0=>true,1=>true,2=>true,heal:[@g.hero.hp,@g.pet.hp].min<=71)
      peak=[peak,@g.zoom].max
      break if key ? !@g.battle_key : !@g.battle?
    end
    tick(recall:true) if @g.post
    assert_nil @g.battle_key,key.to_s
    if key
      assert @g.event,"Lost #{key}"
      assert_operator peak,:>,1.24
    else
      refute @g.battle?,[@g.step,@g.hero.x,@g.hero.y,@g.pet.x,@g.pet.y,@g.near.select(&:aggro).map { |m| [m.x,m.y,m.id,m.hp] }].inspect
    end
  end

  def test_script_and_road_network
    assert_equal BEATS.keys.sort,SCRIPT.keys.sort
    SCRIPT.each do |k,scene|
      assert scene[:lines].any? { |_,_,tag| !tag },k.to_s
      assert scene[:lines].all? { |who,text| CAST[who] && text.size.between?(1,98) },k.to_s
      scene[:lines].each do |_,_,tag,option|
        next unless tag
        assert_includes 0...[1,SCRIPT.fetch(tag.to_sym)[:options].size].max,option
      end
    end
    [0,8].each do |origin|
      start=LOC[origin]
      queue=[start]
      seen={start=>true}
      queue.each do |x,y|
        [[x-1,y],[x+1,y],[x,y-1],[x,y+1]].each do |p|
          next if seen[p] || !@w.open?(*p)
          seen[p]=true
          queue<<p
        end
      end
      (LOC+POINT.values+PADS.values.flatten(1)+@w.nests.map { |p| p.first(2) }).each do |cell|
        assert_equal(@w.zone(*cell)==8 ? origin==8 : origin==0,!!seen[cell],cell.inspect)
      end
    end
  end

  def walk_route(dest)
    start=[@g.hero.x.round,@g.hero.y.round]
    path=[start]+@w.trail(@g.hero,dest,600)
    assert_equal dest,path.last,"No route to #{@g.current}"
    path.each do |x,y|
      40.times do
        break if @g.hero.at(x,y)<0.14
        dx=x-@g.hero.x; dy=y-@g.hero.y
        # A player following the gold dots using WASD + Shift.
        axis=dx.abs>dy.abs ? [dx<=>0,0] : [0,dy<=>0]
        tick(walk:axis,run:@g.hero.at(x,y)>0.3)
        fight if @g.battle?
      end
      raise "Stuck at #{x},#{y} heading to #{@g.current}" unless @g.hero.at(x,y)<0.17
    end
  end
  def visit(id,on_foot=false)
    assert_equal id,@g.current
    if on_foot
      walk_route(@g.waypoint)
    else
      dest=@g.waypoint
      assert @w.trail(@g.hero,dest,2).any? || @g.hero.at(*dest)<1
      @g.move_party(*dest)
    end
    tick
    fight if @g.battle?
    if @g.portal?
      assert_includes %i[ascend descend],@g.station
      tick(use:true)
      return visit(id,on_foot)
    end
    assert_equal id,@g.station
    tick(use:true)
  end
  def pad(key)
    # Read the instructions, then leave the trainer still while the partner
    # crosses to the other pad. F alone must never bypass the puzzle.
    @g.complete
    41.times { tick }
    assert_equal key,@g.step
    tick(post:PADS[key].first)
    120.times { tick }
    assert_equal BEATS[key][4],@g.step
    assert_nil @g.post
  end
  def play(route,walk)
    assert_equal %w[pikachu],@g.required_ids
    opts={train:route,hall:route==0 ? 0 : 2,cain:route,case:route,ledger:route,uplink:route,broadcast:route}
    assert !@w.open?(136,77) && !@w.open?(38,84)
    110.times do
      if @g.battle_key
        fight
      elsif @g.event
        id=@g.event
        lines=Azure::City.lines(id,@g.record)
        @g.page=lines.size-1
        reload_game
        assert_equal id,@g.event
        assert_equal lines.size-1,@g.page
        if PADS.key?(id)
          pad(id)
        else
          answer=opts.fetch(id,0)
          answer=2 if id==:radio && !@g.done?(:retry) && route==1
          @g.complete(answer)
        end
        if id==:slum
          assert @g.escort
          refute @g.travel(0)
        end
        assert_nil @g.escort if id==:quay
        assert @w.open?(136,77) if id==:uplink
      else
        visit(@g.step,walk)
      end
      break if @g.done?(:home)
    end
    assert @g.done?(:home)
    assert_equal ENDINGS[route],@g.ending
    assert_equal 2,@g.badge_count
    assert_equal route==1,@g.done?(:retry)
    assert @g.morning? && @w.open?(38,84)
    assert_includes @g.evidence,route==0 ? '播音员的证词' : '演习底带'
    assert_includes @g.evidence,route==0 ? '值班簿原件' : '值班簿拓片'
    visit(@g.step,walk)
    assert_equal(route==0 ? :after0 : :after1,@g.event)
    @g.complete
    assert @g.travel(0)
    visit(:bridge,walk)
    @g.complete
    assert @g.free?
    @g.pin=6
    refute @g.free?
  end

  def test_east_route_on_foot
    play(0,true)
  end
  def test_west_route_wrong_signal_and_side_cases
    3.times { @g.complete(0) }
    %i[bell trade bell_done light short].each do |id|
      @g.track(%i[light short].include?(id) ? 2 : 1)
      visit(id,true)
      @g.complete
    end
    fight
    assert_equal :light_done,@g.event
    @g.complete
    assert @g.scarf?
    assert_equal :wreck,@g.step
    assert_nil @g.side(2)
    assert_includes @g.evidence,'夜市的灯'
    assert @g.travel(0)
    play(1,false)
    assert Azure::City.lines(:home,@g.record).any? { |l| l[2]=='bell_done' }
  end

  def test_restart_loss_and_retreat
    3.times { @g.complete }
    %i[wreck hall cain].each { |id| visit(id);@g.complete }
    assert_equal :cain,@g.battle_key
    reload_game
    assert_nil @g.battle_key
    assert_equal '重新挑战',@g.instruction(@g.station)
    tick(use:true)
    @g.hero.hp=0
    tick
    assert_equal 0,@g.zone
    assert_equal @g.hero.max,@g.hero.hp
    assert_equal :cain,@g.step
    visit(:cain)
    @g.move_party(*@w.nearest(109,83))
    tick
    assert_nil @g.battle_key
    assert_equal :cain,@g.step
    visit(:cain)
    fight
    assert_equal :case,@g.event
  end
  def test_saves_do_not_replace_island_or_unknown_chapters
    Dir.mktmpdir do |folder|
      island=Azure::Save.new(folder)
      island.write(v:1,keep:true)
      save=Azure::Save.new(folder,'RebornCity.json')
      save.write(@g.snapshot)
      assert_equal @g.snapshot,Run.new(Grid.new(MAP),{},save.read).snapshot
      assert_equal true,island.read['keep']
      broken=save.read
      broken['story']['step']='broken'
      assert_raises(RuntimeError) { Run.new(@w,{},broken) }
      broken=save.read
      broken['story']['record']={'case'=>-1}
      assert_raises(RuntimeError) { Run.new(@w,{},broken) }
    end
  end
end
