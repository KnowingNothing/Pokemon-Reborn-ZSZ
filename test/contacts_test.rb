class ContactsTest < Minitest::Test
  include Azure::City
  DT=1.0/30
  def setup
    @g=Run.new(Grid.new(CityTest::MAP))
    @g.complete while @g.event
    @home=HOUSES.fetch('home-0-309-433')
    @g.move_party(*@g.door(@home))
    assert @g.enter_house(@home)
    @x,@y=@g.world.point(0,1)
  end
  def separation(a,b)
    Math.hypot(a.x-b.x,(a.y-b.y)/Azure::Contacts::DEPTH)/(a.contact_radius+b.contact_radius)
  end
  def test_trainer_stops_at_resident_and_can_pass_in_front
    host=@g.field_cast.fetch(:resident); hero=@g.hero
    @g.move_party(host.x+3,host.y)
    @g.pet.x,@g.pet.y=hero.x,hero.y+2
    @g.move(hero,-1,0,7)
    assert_in_delta 1,separation(hero,host),0.00001
    assert_operator hero.x,:>,host.x
    @g.dash(hero,-1,0)
    assert_in_delta 1,separation(hero,host),0.00001
    @g.move(hero,0,1,1.4);@g.move(hero,-1,0,2.2)
    assert_operator hero.x,:<,host.x
    assert_operator hero.y,:>,host.y
    assert_operator separation(hero,host),:>,1
  end
  def test_independent_controls_meet_and_can_dodge_apart
    h=@g.hero;p=@g.pet
    h.x,h.y=@x-1.8,@y;p.x,p.y=@x+1.8,@y
    30.times do
      @g.tick(DT,walk:[1,0],steer:[-1,0])
      assert_operator separation(h,p),:>=,0.99999
    end
    assert_in_delta 1,separation(h,p),0.002
    assert_operator h.x,:<,p.x
    @g.tick(DT,walk:[1,0],steer:[-1,0],dodge:true)
    assert_operator h.x,:<,p.x
    assert_in_delta 1,separation(h,p),0.02
    12.times { @g.tick(DT,walk:[0,1],steer:[0,-1]) }
    assert_operator separation(h,p),:>,2.0
  end
  def test_two_opponents_and_a_partner_share_swept_footprints
    @g.hero.x,@g.hero.y=@x,@y+3
    p=@g.pet;p.x,p.y=@x-3,@y
    a=Azure::Actor.new('eevee',@x,@y,95,:wild)
    b=Azure::Actor.new('vaporeon',@x+3,@y,95,:wild)
    @g.near.concat([a,b])
    @g.move(p,1,0,6)
    assert_operator p.x,:<,a.x
    assert_in_delta 1,separation(p,a),0.00001
    @g.move(b,-1,0,6)
    assert_operator b.x,:>,a.x
    assert_in_delta 1,separation(b,a),0.00001
    b.x,b.y=a.x,a.y
    @g.settle_contacts
    assert_operator separation(b,a),:>=,0.99999
    assert_operator @g.pose_travel(p,0.3,0),:<,0.001
    p.form='arceus'
    @g.settle_contacts
    [@g.hero,a,b].each { |other| assert_operator separation(p,other),:>=,0.99999 }
  end
  def test_talk_to_the_station_child_from_the_far_side_of_their_footprint
    @g.leave_house
    x,y=@g.location(:wreck)
    @g.move_party(x,y)
    child=@g.field_cast.fetch([:contact,:wreck])
    @g.move_party(child.x-0.98,child.y-0.98)
    assert_operator @g.hero.at(x,y),:>,2.16
    assert_operator separation(@g.hero,child),:>,1
    assert_equal :wreck,@g.station
    @g.tick(DT,use:true)
    assert_equal :wreck,@g.event
  end
  def test_long_quadruped_has_room_for_its_muzzle
    p=@g.pet
    foe=Azure::Actor.new('nidorino',@x+1.8,@y,100,:wild)
    p.x,p.y=@x-2,@y;@g.near<<foe
    @g.move(p,1,0,6)
    assert_in_delta 1,separation(p,foe),0.00001
    assert_operator foe.x-p.x,:>,1.7
    assert_operator foe.contact_radius,:>,p.contact_radius*2
  end
  def test_mouse_route_passes_a_posted_partner_on_the_way_to_the_goal
    @g.move_party(@x-3,@y)
    assert @g.order(@x,@y)
    90.times { @g.tick(DT) }
    assert_in_delta @x,@g.pet.x,0.04
    assert @g.walk_to(@x+2,@y)
    passed=false
    150.times do
      @g.tick(DT,run:true)
      assert_operator separation(@g.hero,@g.pet),:>=,0.99999
      passed=true if (@g.hero.x-@x).abs<0.5 && (@g.hero.y-@y).abs>0.6
      break unless @g.walking
    end
    assert passed
    assert_operator @g.hero.at(@x+2,@y),:<,0.12
    assert_equal [@x,@y],@g.post
  end
end
