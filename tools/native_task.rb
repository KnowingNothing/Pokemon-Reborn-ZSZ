# Temporary harness loaded by the real Ruby 3.1 embedded in the engine.
# This script is removed before the normal development app is signed.
require 'json'
module RebornTask
  JOB = JSON.parse(File.read(File.join(STAGING, 'job.json')))
  def self.finish(extra={})
    report = {task:JOB.fetch('task'), ruby:RUBY_VERSION, platform:RUBY_PLATFORM,
              game:GAMEVERSION, debug:!!$DEBUG, scratch:$cache.moves[:SCRATCH].basedamage}
    File.write(File.join(STAGING, 'result.json'),JSON.generate(report.merge(extra)))
    STDOUT.flush
    exit! 0
  end
  class << self
    attr_accessor :frames, :inside, :text
  end
  self.frames = 0
  self.inside = 0

  module QuietProfile
    def initialize
      super
      @volume = 0
      @sevolume = 0
      @discordRPC = 0
    end
  end
  module Confirm
    def trigger?(button)
      return true if button == Input::C && RebornTask.inside == 0 && RebornTask.frames % 12 == 0
      super
    end
  end
  module FirstMessage
    def pbMessageDisplay(win, message, *args, **kwargs, &block)
      if $game_map && $game_map.map_id == 51
        RebornTask.text = message.sub(/[\x01\s]+\z/,'')
        RebornTask.inside = 1
      end
      super
    end
  end
  module Frame
    def update
      super
      RebornTask.frames += 1
      if RebornTask.inside > 0
        RebornTask.inside += 1
        if RebornTask.inside == 48
          bmp = Graphics.snap_to_bitmap
          bmp.to_file(File.join(RebornTask::STAGING,'scene.png'))
          bmp.dispose
          RebornTask.finish(map: $game_map.map_id, dialogue: RebornTask.text,
            action:getMoveName(:SCRATCH), profile:RTP.getSaveFolder, first:_INTL("New Game"))
        end
      end
      raise 'First map did not load' if RebornTask.frames > 650
    end
  end
end
raise 'Unsafe test profile' unless File.realpath(RTP.getSaveFolder) == RebornTask::PROFILE
raise 'Updater is active' if Updater.shouldUseBuiltInUpdater?

# Verify the actual sprite transforms used by island, city and story entry
# points. A title plate or a contracting capture has its own presentation.
if %w[field city world kanto].include?(RebornTask::JOB.fetch('task'))
  module RebornTask::FieldScaleProbe
    def draw_district
      super
      x,y=Azure::City.origin(@g.zone);w,h=Azure::City.size(@g.zone)
      raise "Camera beyond painted district #{@g.zone}" if sx(x)>1 || sy(y)>1 || sx(x+w)<Azure::W-1 ||
        (@scene.mode!=:dialogue && sy(y+h)<Azure::H-1)
    end

    def field_art(id,human,dir,frame,x,y,height,z,alpha=255,clip=:idle)
      sprite=super
      return sprite unless @on_ground && sprite
      # The capture effect draws a second, contracting :hurt cel at the ball.
      return sprite if clip==:hurt && !@actor_feet
      region=sprite.src_rect
      raise "Invalid live surface #{id}" unless region.x==0 && region.y==0 && region.width>3 && region.height>3 &&
        region.width<=sprite.bitmap.width && region.height+2<sprite.bitmap.height && @mesh_density>0
      metres=human ? Azure::Canvas::CAST_METRES.fetch(id,Azure::Canvas::TRAINER_METRES) : field_height(id,false,1.0)
      measured=sprite.zoom_y*@mesh_density/metres
      expected=map_metre*Azure::PIXELS
      unless human
        # Live actors use their floor coordinates, including during a lunge.
        # Scripted pool and altar marks supply their own calibrated height.
        fit=@field_actor ? field_fit(id,@field_actor.x,@field_actor.y) : height/field_height(id)
        raise "Invalid fitted size #{id}: #{fit}" unless fit>0 && fit<=1.0001
        expected*=fit
      end
      raise "Field scale changed for #{id}/#{clip} in zone #{@g.zone}" if (measured-expected).abs>expected*0.001
      sprite
    end
  end
  Azure::Canvas.prepend(RebornTask::FieldScaleProbe)
end

if RebornTask::JOB.fetch('task') == 'compile'
  # One group for each related set of data tables. Never overwrite messages.dat
  # or regenerate animations from the unavailable original animation project.
  def cprint(value)
    puts value.strip if value.start_with?('Saved')
  end
  tasks = RebornTask::JOB.fetch('groups')
  compileConnections if tasks.include?('connections')
  compileTypes if tasks.include?('types')
  compileMons if tasks.include?('species')
  compileMoves if tasks.include?('moves')
  compileItems if tasks.include?('items')
  compileAbilities if tasks.include?('abilities')
  compileMapData if tasks.include?('maps')
  compileMetadata if tasks.include?('metadata')
  compileFields if tasks.include?('fields')
  compileTrainerTypes if tasks.include?('classes')
  compileNatures if tasks.include?('natures')
  $cache = Cache_Game.new
  compileTrainers if tasks.include?('trainers')
  compileBosses if tasks.include?('bosses')
  compileTownMap if tasks.include?('town')
  compileBTData if tasks.include?('tower')
  compileFieldNotes if tasks.include?('notes')
  $cache = Cache_Game.new
  RebornTask.finish(groups:tasks)
elsif RebornTask::JOB.fetch('task').start_with?('close-')
  module RebornTask::Close
    def elapsed
      return 2.9 if RebornTask::JOB['task']=='close-dialogue' && @count==6
      super
    end
    def poll
      super
      @click=nil
      @count=(@count||0)+1
      scenario=RebornTask::JOB['task'].split('-').last
      @click=:city if @count==3 && scenario!='title'
      @click=:advance if scenario=='dialogue' && @count==6
      if @count==10
        if scenario=='reel'
          game.complete while game.event
          @game=Azure::City::Reel.new(game,'call',@power)
          resume
          @click=:advance
        elsif %w[house resident].include?(scenario)
          game.complete while game.event
          home=Azure::City::HOUSES.fetch('home-0-309-433')
          game.move_party(*game.door(home));game.enter_house(home);resume
          if scenario=='resident'
            game.move_party(*game.world.evidence);game.room_action;menu(:resident)
          end
        elsif %w[play map globe].include?(scenario)
          game.complete while game.event
          resume
          open_atlas(true) if scenario=='map'
          open_world if scenario=='globe'
          game.avatar=2 # deliberately dirty, no periodic save before close
        end
      end
      if @count==12
        observed=if reel? && mode==:dialogue then 'reel'
                 elsif game.house && mode==:play then 'house'
                 else mode.to_s
                 end
        raise "Wrong scene #{mode}" unless observed==scenario
        path=File.join(RebornTask::STAGING,'result.json')
        File.write(path,JSON.generate(mode:scenario,profile:RTP.getSaveFolder))
        require File.join(RebornTask::STAGING,'window_close.bundle')
      end
    end
  end
  Azure::Scene.prepend(RebornTask::Close)
  PokemonOptions.prepend(RebornTask::QuietProfile)
elsif RebornTask::JOB.fetch('task') == 'kanto'
  load File.join(RebornTask::STAGING, 'kanto_probe.rb')
  Azure::Scene.prepend(RebornTask::BookDriver)
  PokemonOptions.prepend(RebornTask::QuietProfile)
elsif RebornTask::JOB.fetch('task') == 'world'
  load File.join(RebornTask::STAGING, 'world_probe.rb')
  Azure::Scene.prepend(RebornTask::GlobeDriver)
  PokemonOptions.prepend(RebornTask::QuietProfile)
elsif RebornTask::JOB.fetch('task') == 'return'
  load File.join(RebornTask::STAGING,'return_probe.rb')
  Azure::Scene.prepend(RebornTask::ReturnDriver)
  PokemonOptions.prepend(RebornTask::QuietProfile)
elsif RebornTask::JOB.fetch('task') == 'night'
  load File.join(RebornTask::STAGING,'night_probe.rb')
  Azure::Scene.prepend(RebornTask::NightDriver)
  PokemonOptions.prepend(RebornTask::QuietProfile)
elsif RebornTask::JOB.fetch('task') == 'city'
  load File.join(RebornTask::STAGING, 'city_probe.rb')
  Azure::Scene.prepend(RebornTask::CityDriver)
  PokemonOptions.prepend(RebornTask::QuietProfile)
elsif RebornTask::JOB.fetch('task') == 'field'
  load File.join(RebornTask::STAGING, 'field_probe.rb')
  Azure::Scene.prepend(RebornTask::IslandDriver)
  PokemonOptions.prepend(RebornTask::QuietProfile)
else
  # Exercise the real new-mode selector and switch to stock Reborn.
  module RebornTask::ChooseClassic
    def poll
      super
      @click=:classic
    end
  end
  Azure::Scene.prepend(RebornTask::ChooseClassic)
  PokemonOptions.prepend(RebornTask::QuietProfile)
  Kernel.singleton_class.prepend(RebornTask::FirstMessage)
  Graphics.singleton_class.prepend(RebornTask::Frame)
  Input.singleton_class.prepend(RebornTask::Confirm)
end
