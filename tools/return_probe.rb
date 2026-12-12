# Native regression for the continuing city slot, sibling handoff, bag and evolution film.
module RebornTask::ReturnDriver
  def main
    @frames=@switches=0;@trips=[];@shots=[]
    # Exercise the BGM selection for both villages, including resumed reels.
    $Settings.volume=$Settings.sevolume=1
    super
  rescue StandardError => ex
    STDERR.write("return #{mode} #{game.respond_to?(:kind) ? game.kind : game.step}: #{ex.full_message}\n")
    STDERR.flush;exit! 1
  end
  def elapsed; 0.10; end
  def tap(key); @press==key; end
  def held(key); (@held||[]).include?(key); end
  def photo(key)
    return if @shots.include?(key)
    @shots<<key
    b=Graphics.snap_to_bitmap
    b.to_file(File.join(RebornTask::STAGING,"return-#{key}.png"));b.dispose
  end
  def poll
    super;@frames+=1;@press=@click=nil;@held=[];@mouse=[-1,-1]
    raise "Stalled #{reel? ? [game.script.key,game.n,game.cue.goal] : game.step}" if @frames>2700
    if mode==:title
      @click=:city if @frames>2
    elsif !@seeded && mode==:dialogue
      parent=game;parent.complete while parent.event
      parent.begin_event(:hall);parent.complete(1)
      parent.instance_variable_set(:@event,nil)
      parent.record.merge!('home'=>0,'after0'=>0,'bridge'=>0)
      parent.set_step(:after0)
      parent.train('cyndaquil')['xp']=11*24
      parent.recruit('eevee')
      @seeded=true;resume
    elsif mode==:evolution
      @press=:RETURN
    elsif mode==:ceremony
      t=clock-ceremony[2]
      photo('ascent') if t>1.5
      photo('flash') if (t-2.8).abs<0.05
      photo('evolution') if t>3.1
    elsif mode==:dialogue
      if choice_open
        @click=[:vote,1] if clock-changed_at>0.24
      else
        @press=:F
      end
    elsif mode==:play && !reel?
      if game.endings.key?('return_train')
        raise 'Missing key items' unless %w[receipt sketch].all? { |id| game.count_item(id)==1 }
        raise 'Sibling handoff did not run' unless @switches==2 && @during_fight
        raise 'Evolution lost' unless game.bag.key?('quilava') && (%w[ascent flash evolution]-@shots).empty?
        raise 'Missing chapter' unless @trips==%w[return_rift return_train]
        persist
        restored=Azure::City::Run.new(game.world,@power,@store.read)
        raise 'Return receipt lost after restart' unless restored.count_item('receipt')==1
        return RebornTask.finish(profile:RTP.getSaveFolder,chapters:@trips,handoffs:@switches,combat_handoff:@during_fight,receipt:true,evolved:'quilava',shots:@shots)
      end
      return unless game.bag.key?('quilava')
      unless @checked_wilds
        @wild_frames ||= 0
        @wild_frames+=1
        if @wild_frames==1
          game.land(29)
        elsif @wild_frames==11
          photo('wild-forest')
          game.move_party(*Azure::City.position(29,330,390))
        elsif @wild_frames==14
          raise 'High grass did not start a field encounter' unless game.battle?
          photo('wild-grass')
          game.land(30)
          game.move_party(*Azure::City.position(30,370,250))
        elsif @wild_frames==25
          photo('wild-pass')
          game.land(31)
          game.move_party(*Azure::City.position(31,370,280))
        elsif @wild_frames==35
          photo('wild-cave')
          game.land(0)
          @checked_wilds=true
        end
        return
      end
      raise 'Cannot find the iron gate' unless game.next_journey==:iron_gate
      game.move_party(*game.location(:iron_gate));@press=:F
    elsif mode==:play && reel?
      g=game;@trips<<g.script.key unless @trips.include?(g.script.key)
      if [19,28,18].include?(g.zone) && !g.battle_key && !g.lit
        @arrivals||={}
        stay=clock-(@arrivals[[g.zone,g.n,g.plane]] ||= clock)
        return if stay<0.7
        photo("town-#{g.zone}") if g.zone!=18
        photo("temple-#{g.n}") if g.zone==18
      end
      if g.battle_key
        if g.dual_plane? && !@during_fight
          @during_fight=true;@press=:C
          return
        end
        @held=%i[J K L];@press=:Q if [g.hero.hp,g.pet.hp].min<75
        8.times do
          break unless g.battle_key
          g.tick(1.0/30,0=>true,1=>true,2=>true,heal:[g.hero.hp,g.pet.hp].min<75)
        end
      elsif g.lit
        return
      elsif g.kind=='planes'
        if g.plane==0 && g.instance_variable_get(:@runes).include?(0)
          @press=:C;@switches+=1
        else
          photo("plane-#{g.plane}")
          g.move_party(*(g.plane==0 ? g.waypoint : g.pair));@press=:F
        end
      elsif g.kind=='duo'
        g.move_party(*g.waypoint) if g.hero.at(*g.waypoint)>0.75
        g.order(*g.pair) unless g.post
      else
        g.move_party(*g.waypoint) unless g.station
        @press=g.kind=='song' ? g.pattern[g.count].to_sym : :F
      end
    end
  end
end
