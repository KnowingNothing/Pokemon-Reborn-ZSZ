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

  def test_forest_branches_return_to_camp_and_restore_in_cave
    @g.complete while @g.event
    @g.wild.clear
    @g.land(3)
    [29,31,30,16,30,29,3].each do |dest|
      from=@g.zone
      @g.move_party(*GATES[from].fetch(dest))
      assert_equal dest,@g.station
      tick(use:true)
      assert_equal dest,@g.zone
      refute @g.abroad?
      assert @g.seen?(dest,GATES[dest].fetch(from))
      @g=Run.new(@w,{},JSON.parse(JSON.generate(@g.snapshot)))
      @g.wild.clear
      assert_equal dest,@g.zone
    end
    CAVERNS.each do |z,entries|
      entries.each do |x,y|
        assert @w.walk?(*Azure::City.position(z,x,y))
        refute @w.walk?(*Azure::City.position(z,x,y-20))
      end
    end
    # Players arriving at a gate should be able to walk straight away from it.
    # A detour found by click-to-walk can hide a rock across the entrance.
    [[29,3,360,353], [29,31,160,150], [31,29,130,303],
     [31,30,600,166], [30,31,380,256]].each do |z,from,x,y|
      assert @w.walk_segment?(*GATES[z].fetch(from),*Azure::City.position(z,x,y)), "#{from} -> #{z}"
    end
  end

  def test_only_brushing_the_nest_reveals_the_wild_partner
    @g.complete while @g.event
    @g.land(29)
    w=@g.wild.find { |a| a.id=='eevee' && @w.zone(*a.home)==29 }
    assert w
    @g.move_party(*Azure::City.position(29,350,390))
    refute_includes @g.near,w
    @g.move_party(*Azure::City.position(29,330,390))
    tick
    assert_includes @g.near,w
    assert w.aggro
    assert @g.battle?
    assert @g.fx.any? { |e| e[:kind]==:rustle }
    assert_equal 29,@g.zone
  end

  def test_side_path_supplies_are_reachable_and_cannot_be_farmed_by_reloading
    @g.complete while @g.event
    @g.wild.clear
    CACHES.each do |z,items|
      @g.land(z)
      items.each do |xy,kind,name,_|
        assert @g.walk_to(*xy),name
        1700.times { break unless @g.walking; tick(run:true) }
        assert_equal :trail_cache,@g.station,name
        before=[@g.potions,@g.balls,@g.training['credits']]
        tick(use:true)
        expected=before.dup
        expected[%w[heal ball stone].index(kind)]+=kind=='stone' ? 3 : 2
        assert_equal expected,[@g.potions,@g.balls,@g.training['credits']]
        @g=Run.new(@w,{},JSON.parse(JSON.generate(@g.snapshot)))
        @g.wild.clear
        @g.refresh
        refute @g.nearby_cache
      end
    end
  end

  def test_big_partner_clears_the_player_inside_the_factory_door
    @g.complete while @g.event
    @g.land(2)
    @g.move_party(*GATES[2].fetch(13))
    @g.crossing(13)
    assert_equal 13,@g.zone
    35.times { @g.tick(1.0/60,walk:[0,-1],follow_gap:3.6) }
    60.times { @g.tick(1.0/60,follow_gap:3.6) }
    assert @w.walk?(@g.pet.x,@g.pet.y)
    assert_operator @g.pet.distance(@g.hero),:>,3.1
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
      keys={0=>true,1=>true,2=>true,heal:[@g.hero.hp,@g.pet.hp].min<=71}
      reserve=@g.bag.reject { |id,_| id==@g.pet.id }.max_by(&:last)
      keys[:slot]=reserve[0] if reserve && @g.pet.hp<@g.pet.max*0.55 && reserve[1]>@g.pet.hp+20
      tick(keys)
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
        assert_includes 0...[tag=='cain' ? 2 : 1,SCRIPT.fetch(tag.to_sym)[:options].size].max,option
      end
    end
    LOC.each_index do |origin|
      next if SETS.key?(origin)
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
      GATES[origin].each do |z,cell|
        assert GATES[z][origin]
        assert seen[cell]
      end
      (LOC.compact+POINT.values+PADS.values.flatten(1)+@w.nests.map { |p| p.first(2) }).each do |cell|
        assert_equal(@w.zone(*cell)==origin,!!seen[cell],cell.inspect)
      end
    end
  end

  def walk_route(dest,interaction=nil)
    # Follow the on-screen trail. Encounters and pedestrians can change
    # which side is free between two consecutive dots.
    12.times do
      return if interaction && @g.station==interaction && @g.hero.at(*dest)<2.2
      path=@g.guide_route(dest,600)
      refute_empty path,"No route to #{@g.current}"
      endpoint=path.last
      assert_operator Math.hypot(endpoint[0]-dest[0],endpoint[1]-dest[1]),:<,1.7
      path.each do |x,y|
        40.times do
          break if @g.hero.at(x,y)<0.14
          dx=x-@g.hero.x; dy=y-@g.hero.y
          axis=if dx.abs>dy.abs*1.9
            [dx<=>0,0]
          elsif dy.abs>dx.abs*1.9
            [0,dy<=>0]
          else
            [dx<=>0,dy<=>0]
          end
          tick(walk:axis,run:@g.hero.at(x,y)>0.3)
          fight if @g.battle?
        end
        break if @g.hero.at(x,y)>=0.17
      end
      return if @g.hero.at(*endpoint)<0.17
      # A diagonally painted bend may need a finer turn than an eight-way
      # key press. Click the ground there and still cover the route on foot.
      if @g.walk_to(*dest)
        1400.times do
          tick(run:true)
          fight if @g.battle?
          break unless @g.walking
        end
        return if @g.hero.at(*endpoint)<0.17 || @g.hero.at(*dest)<0.17
      end
    end
    flunk "No walkable trail from #{@g.hero.x},#{@g.hero.y} to #{dest} for #{@g.current}"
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
      assert_equal @g.next_exit,@g.station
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
    opts={night_message:route,train:route,hall:route==0 ? 0 : 2,case:route,ledger:route,uplink:route,broadcast:route}
    refute @w.open?(*Grid::ROOTS[1])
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
        assert @w.open?(*Grid::ROOTS[1]) if id==:uplink
      else
        visit(@g.step,walk)
      end
      break if @g.done?(:home)
    end
    assert @g.done?(:home)
    assert_equal ENDINGS[route],@g.ending
    assert_equal 2,@g.badge_count
    assert_equal route==1,@g.done?(:retry)
    assert @g.morning? && @g.barrier(0,8).nil?
    assert_includes @g.evidence,'演习底带'
    assert_includes @g.evidence,route==0 ? '值班簿原件' : '值班簿拓片'
    visit(@g.step,walk)
    assert_equal(route==0 ? :after0 : :after1,@g.event)
    @g.complete
    assert @g.travel(0)
    assert_equal :iron_gate,@g.current
    @g.move_party(*@g.location(:bridge))
    @g.interact
    assert_equal :bridge,@g.event
    @g.complete
    refute @g.free?
    @g.pin=6
    refute @g.free?
  end

  def test_east_route_on_foot
    play(0,true)
  end
  def test_west_route_wrong_signal_and_side_cases
    @g.complete(0) while @g.event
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
    @g.complete while @g.event
    %i[wreck hall].each { |id| visit(id); @g.complete }
    assert_equal :cain,@g.event
    @g.complete
    assert_equal :cain,@g.battle_key
    reload_game
    assert_nil @g.battle_key
    visit(:cain)
    @g.hero.hp=0
    tick
    assert_equal @g.hero.max,@g.hero.hp
    assert_equal :cain_after,@g.event
    assert_equal 1,@g.record['cain']
    @g.complete
    assert_equal :depot,@g.step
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
  def test_legacy_progress_and_map
    @g.complete(0) while @g.event
    @g.begin_event(:bell);@g.complete
    old=JSON.parse(JSON.generate(@g.snapshot))
    old.delete('chart')
    old['x']=96.0; old['y']=43.0; old['beacons']=[0,1,6]
    migrated=Run.new(Grid.new(MAP),{},old)
    assert_equal LOC[6],[migrated.hero.x,migrated.hero.y]
    assert_equal :trade,migrated.current
    assert_equal :wreck,migrated.step
    refute migrated.guided
    assert_equal 96.0,old['x']
    assert_equal old['story']['record'],migrated.record
    @g=migrated
    @g.mark_destination(2,POINT[:depot])
    reload_game
    assert @g.guided
    assert_equal POINT[:depot],@g.destination
    assert_equal GATES[6][2],@g.waypoint
    assert @g.seen?(6,LOC[6])
    refute @g.seen?(2,POINT[:depot])
  end
  def explore(id)
    @g.mark_destination(@w.zone(*POINT[id]),POINT[id])
    # Traverse intermediate districts using the same exits as the player.
    12.times do
      break unless @g.portal?
      dest=@g.next_exit
      walk_route(@g.waypoint,dest)
      assert_equal dest,@g.station
      tick(use:true)
      assert_equal dest,@g.zone
    end
    walk_route(POINT[id],@g.landmark_id(id))
    assert_equal @g.landmark_id(id),@g.station,id.to_s
    tick(use:true)
    assert @g.event
    @g.complete
  end
  def test_all_discoveries_fully_reachable_without_fast_travel
    play(0,false)
    %i[gull melody conch].each { |key| explore(key) }
    assert @g.barrier(4,0)
    [0,1,2,1].each { |n| @g.note_input(n) }
    assert_empty @g.notes
    SONG.each { |n| @g.note_input(n) }
    assert_equal :ferryman,@g.event
    @g.complete
    assert_nil @g.barrier(0,4)
    assert @g.bag.key?('lapras')
    refute_nil @g.barrier(9,15)
    # Water from the song encounter and a wild fire partner open the same
    # fixtures for a trainer who adopted only Bulbasaur at the hall.
    fire=@g.wild.find { |w| w.type==:fire && !w.trial }
    @g.move_party(*fire.home); @g.damage(fire,fire.hp); assert @g.capture
    {prism:'lapras',coil:'pikachu',root:'bulbasaur',ice:fire.id}.each do |key,id|
      explore(key)
      50.times { tick }
      @g.swap(id)
      tick(0=>true)
      assert_nil @g.event
      12.times { tick; break if @g.event }
      assert_equal :"#{key}_on",@g.event
      @g.complete
      assert @g.activated?(key)
    end
    assert_nil @g.barrier(9,15)
    %i[plume shadow braid masked seedling seed gloves blanket].each { |k| explore(k) }
    assert_operator @g.balls,:>=,12
    assert_operator @g.potions,:>=,8
    %i[sky years].each do |key|
      explore(key)
      fight
      @g.complete
    end
    old_sites=SITES.keys.select { |k| @w.zone(*POINT[k])<17 }
    (old_sites.reject { |k| @g.inspected?(k) }).each { |k| explore(k) }
    reload_game
    assert old_sites.all? { |k| @g.inspected?(k) && @g.seen?(@w.zone(*POINT[k]),POINT[k]) }
    assert_equal 17,@g.beacons.size
    magnet=@g.wild.find { |a| a.id=='magnemite' }
    @g.move_party(*magnet.home);@g.damage(magnet,magnet.hp);assert @g.capture
    assert_empty Azure::CITY_SPECIES.keys-@g.bag.keys
    assert @g.done?(:home)
    assert_equal 2,@g.badge_count
  end
  def test_click_npc_and_cross_gate
    @g.complete while @g.event
    @g.approach(:wreck,POINT[:wreck])
    145.times { tick }
    assert_equal :wreck,@g.event
    assert_in_delta 1.5,@g.hero.at(*POINT[:wreck]),0.23
    @g.complete
    @g.approach(1,GATES[0][1])
    490.times { tick }
    assert_equal 1,@g.zone
    assert_nil @g.walking
  end
  def test_mouse_and_keyboard_keep_a_moving_partner_in_step
    @g.complete while @g.event
    @g.land(16)
    [:mouse,:keyboard].each do |controls|
      @g.move_party(*Azure::City.position(16,430,280))
      assert @g.walk_to(*Azure::City.position(16,540,270)) if controls==:mouse
      30.times { tick(controls==:mouse ? {} : {walk:[1,0]}) }
      assert_operator @g.pet.walk,:>,0.4
      assert_operator @g.hero.walk,:>,3
      assert_operator @g.pet.x,:<,@g.hero.x-1.1
      assert_in_delta 1.5,@g.pet.distance(@g.hero),0.1
    end
  end

  def test_mouse_routes_to_all_exits
    @g.complete while @g.event
    # Keep a quiet map to isolate navigation from combat interruption.
    @g.wild.clear
    GATES.each_with_index do |exits,z|
      exits.each_value do |xy|
        @g.move_party(*LOC[z])
        assert @g.walk_to(*xy)
        1300.times do
          tick(run:true)
          break unless @g.walking
        end
        assert_operator @g.hero.at(*xy),:<,0.1,"Missed exit #{xy} in #{DISTRICTS[z]}"
      end
    end
    @g.land(0)
    @g.walk_to(*POINT[:wreck])
    tick(walk:[-1,0])
    refute @g.walking
  end
end

require_relative '../expedition/city/compass'
class CityTest
  def test_atlas_projection_and_visibility
    assert_equal [32,10],LAYERS.values.map(&:length)
    refute @g.sail(:homeport)
    @g.complete while @g.event
    home=PORTS[:homeport]
    assert_equal :open,@g.visibility(home)
    assert_in_delta 4845,home.km(PORTS[:reborn]),5
    PORTS.each_value do |p|
      assert (p.uv.all? { |u| u.between?(0,1) })
      cam=Compass.new(p.key)
      cam.zoom(9)
      assert_equal 5.0,cam.scale
      px,py=cam.project(*p.uv)
      assert px.between?(0,1440) && py.between?(79,719)
      refute @g.sail(p.key) unless p==home
    end
    cam=Compass.new(:homeport)
    target=cam.project(*home.uv)
    cam.zoom(2.3,target)
    assert_in_delta target.first,cam.project(*home.uv).first,0.1
    @g.set_step(:quay)
    refute @g.sail(:homeport)
    assert @g.barrier(4,17)
  end

  def tide_event(id,pick=0)
    visit(id,true)
    assert_equal id,@g.event
    @g.page=1
    reload_game
    @g.complete(pick)
  end

  def interlude(answer)
    # A pre-world saved case with the bell errand active.
    @g.complete while @g.event
    @g.begin_event(:bell);@g.complete
    @g.land(6)
    prev=JSON.parse(JSON.generate(@g.snapshot))
    prev['chart'].delete('mooring')
    @g=Run.new(@w,{},prev)
    assert @g.sail(:homeport)
    assert_equal :visited,@g.visibility(PORTS[:homeport])
    assert_equal :lost,@g.visibility(PORTS[:origin])
    refute @g.sail(:origin)
    assert @g.barrier(17,18)
    tide_event(:greet)
    if answer==1
      [:shoal,:parcel].each { |k| explore(k) }
      assert_equal :signal,@g.visibility(PORTS[:otaru])
      refute @g.sail(:otaru)
    end
    tide_event(:bowl)
    tide_event(:breath,answer)
    tide_event(:banyan)
    assert_equal :open,@g.visibility(PORTS[:origin])
    assert_nil @g.barrier(17,18)
    assert @g.sail(:origin) if answer==0
    tide_event(:landing)
    [:amber,:stranger].each { |k| explore(k) }
    tide_event(:moon)
    assert @g.second_voice?
    if answer==0
      assert @g.sail(:reborn)
      reload_game
      refute @g.second_voice?
      assert @g.sail(:origin)
      assert @g.second_voice?
    end
    # Approach like a player clicking the glyph, rather than warping onto a pad.
    @g.approach(:sun,POINT[:sun])
    950.times { tick;break if @g.event }
    assert_equal :sun,@g.event
    @g.complete
    270.times { tick;break if @g.event }
    assert_equal :hinge,@g.event
    reload_game
    @g.complete
    refute @g.second_voice?
    assert_equal :signal,@g.visibility(PORTS[:reverse])
    tide_event(:verdict,answer)
    assert_equal 17,@g.zone
    tide_event(:supper)
    assert_nil @g.tides
    tide_event(:music_after)
    reload_game
    assert_equal answer,@g.record['breath']
    assert_equal answer,@g.record['verdict']
    assert_equal :signal,@g.visibility(PORTS[answer==0 ? :archive : :names])
    refute @g.sail(answer==0 ? :archive : :names)
    assert @g.sail(:origin)
    tide_event(:altar_after)
    assert @g.sail(:reborn)
    assert_equal prev.values_at('x','y'),[@g.hero.x,@g.hero.y]
    assert_equal [:trade,:wreck,0],[@g.current,@g.step,@g.badge_count]
  end
  def test_tides_original; interlude(0); end
  def test_tides_prediction; interlude(1); end
end

require_relative 'kanto_test'

require_relative 'homes_test'
require_relative 'contacts_test'

require_relative 'night_train_test'
