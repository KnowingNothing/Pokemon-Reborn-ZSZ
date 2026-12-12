# The optional interlude runs alongside the case. Its progress is derived from
# completed scenes, so no cursor can get out of sync with the saved choices.
module Azure
  module City
    TIDE_BEATS={
      greet:[11,:greet,:ning,'在码头认领一封家书'],
      bowl:[11,:bowl,:mum,'过桥回家吃面'],
      breath:[11,:breath,:ning,'去东边听许宁排练'],
      banyan:[11,:banyan,:ning,'到榕树下听回声'],
      landing:[11,:landing,:tide,'走进外庭的莲台'],
      moon:[11,:moon,:tide,'到西边的月亮上'],
      sun:[11,:sun,:tide,'在日台替林舟应门'],
      hinge:[11,:hinge,:tide,'等另一双脚落地'],
      verdict:[11,:verdict,:aspect,'登上北阶见证归还'],
      supper:[11,:bowl,:mum,'带林舟回家吃面'],
      music_after:[11,:breath,:ning,'一封新的回信'],
      altar_after:[11,:verdict,:aspect,'再访始源之殿']
    }.freeze
    TIDE_ORDER=%i[greet bowl breath banyan landing moon hinge verdict supper].freeze

    class Run
      attr_reader :patience
      def abroad?; zone==17 || zone==18; end
      def tides
        next_id=TIDE_ORDER.find { |k| !done?(k) }
        next_id==:hinge ? :sun : next_id
      end
      def second_voice?; zone==18 && tides==:sun; end
      def tide_visit
        return tides if tides
        zone==18 ? :altar_after : :music_after
      end
      def tide_header
        second_voice? ? '林舟   ·   日台' : '间章   门外的人'
      end
      def finish_tide(id)
        clear_marker
        @route_key=nil
        case id
        when :banyan
          say('塔下的路通往阿尔宙斯的外庭。按 M、T 查看神域。',4)
        when :moon
          # The two charts occupy different floors of the same point.
          # The first avatar stays on the moon; the pet crosses with the camera.
          move_party(*City.position(18,606,173))
          @entered=time
          say('现在由你扮演林舟。踩金环，按 F 叫伙伴帮忙。',5)
        when :sun
          walk_to(*POINT[:sun])
          order(*POINT[:pawprint])
        when :hinge
          sound('Heal Bell')
          move_party(*POINT[:moon])
          @entered=time
          say('你们听见了彼此。回到林渡的视角。',3.2)
        when :verdict
          land(17)
          move_party(*POINT[:banyan])
        when :supper
          sound('Heal Bell')
          say('间章完。可回访许宁，或按 M 在重生市接续原来的任务。',5.6)
        end
      end
      def heart_tick(dt)
        held=second_voice? && hero.at(*POINT[:sun])<0.9 && pet.at(*POINT[:pawprint])<0.9
        @patience=held ? (@patience||0)+dt : 0
        if @patience>=1.3
          @patience=0
          begin_event(:hinge)
        end
      end
    end
  end
end
