# Exercises the same controller and renderer as the shipped Mac app in a private profile.
module RebornTask::NightDriver
  def main
    @shots={};@seen=[];@frames=0;@lamps=0;@encounters=[]
    $Settings.volume=$Settings.sevolume=1
    super
  rescue StandardError => ex
    STDERR.write("night #{mode} #{game.step} #{script_id} #{page}: #{ex.full_message}\n")
    STDERR.flush;exit! 1
  end
  def elapsed; mode==:dialogue ? 0.23 : 1.0/30; end
  def tap(key); key==@press; end
  def held(key); (@held||[]).include?(key); end
  def shot(name)
    return if @shots[name]
    b=Graphics.snap_to_bitmap
    b.to_file(File.join(RebornTask::STAGING,"night-#{name}.png"))
    @shots[name]=[b.width,b.height]; b.dispose
  end
  def poll
    super;@mouse=[-1,-1];@click=@press=nil;@held=[]
    @frames+=1
    raise 'First act stalled' if @frames>4100
    case mode
    when :title then @click=:city if @frames>2
    when :dialogue
      info=current_shot
      @seen<<script_id unless @seen.include?(script_id)
      if info && %w[msg_food tail_phone wet_ears track_ear knob rear_exit addresses queue number_zero act_title].include?(info['cue']) && (clock-changed_at>=0.22 || !info['kind'])
        shot(info['cue'])
      end
      shot('shelter-lit') if info && info['cue']=='lights_on' && clock-changed_at>1.05
      if info && !info['kind'] && !@paused_line && info['cue']=='msg_food'
        @paused_line=true;return
      end
      if choice_open
        return if clock-changed_at<=0.23
        shot('adopt') if script_id==:hall
        @click=[:vote,{night_message:1,train:1,hall:1,ledger:1}.fetch(script_id,0)]
      elsif info && info['kind']=='knob' && !@knob
        @knob=clock;@press=:RETURN
      else
        @press=:F
      end
    when :evolution then @press=:ESCAPE
    when :bag
      if bag_tab==3
        raise 'Half ticket disappeared' unless bag_entries.include?('ticket')
        shot('clue');@press=:B
      else
        shot('bag');@click=[:bag_tab,3]
      end
    when :play
      unless @opened_bag
        @opened_bag=true;@press=:B
        return
      end
      if game.done?(:volt)
        raise 'Missing audience lights' unless @lamps>=1 && game.gym_lights==5 && @shots.key?('shelter-lit')
        flags=Azure::City.story_flags(game.record)
        raise 'Choice lost' unless flags.values_at('intro_tone','ticket_clue','adoption','ledger_choice')==%w[playful knocked cyndaquil aster]
        raise 'Unexpected starter' unless game.bag.key?('cyndaquil') && !game.bag.key?('mudkip')
        raise 'Missing set' unless (Azure::City::CUTS.keys-@seen).empty?
        persist
        RebornTask.finish(profile:RTP.getSaveFolder,flags:flags,scenes:@seen,encounters:@encounters,
          combat_lamp_rows:@lamps,lamp_rows:game.gym_lights,screens:@shots,frames:@frames,real_time_pacing:false)
      elsif game.battle_key || game.battle?
        key=game.battle_key
        @encounters<<key if key && !@encounters.include?(key)
        shot("arena-#{key}") if key && game.zoom>1.28
        @held=%i[J K L];@press=:Q if [game.pet.hp,game.hero.hp].min<76
        5.times do
          break unless game.battle_key || game.battle?
          game.tick(1.0/30,0=>true,1=>true,2=>true,heal:[game.hero.hp,game.pet.hp].min<76)
          @lamps=[@lamps,game.gym_lights].max if key==:gym
        end
      elsif Azure::City::PADS.key?(game.step) && game.done?(game.step)
        pads=Azure::City::PADS.fetch(game.step)
        unless @ordered
          game.move_party(*pads.last)
          raise 'Cannot order to cyan pad' unless game.order(*pads.first)
          @ordered=true
        end
      elsif game.portal?
        game.move_party(*game.waypoint)
        raise "Missing exit for #{game.step}" unless game.station==game.next_exit
        @press=:F
      else
        goal=game.location(game.step)
        game.move_party(*game.world.nearest(goal[0],goal[1]+0.9)) unless game.station==game.step
        @press=:F
      end
    end
  end
end
