module Azure
  class Canvas
    # Clear silhouette width and height, in display metres, on a narrow
    # passage and an open floor. The camera can then frame the whole group.
    FIELD_SPACE={
      street: [3.35,2.85,6.2,5.1], room: [3.2,2.75,4.9,4.0],
      arena: [3.4,2.9,7.0,5.6], outdoors: [3.8,3.2,10.2,7.6],
      sanctuary: [3.6,3.0,8.6,6.9]
    }.freeze
    def space_for_zone
      return :room if @g.house
      return :outdoors unless @g.city?
      case @g.zone
      when 8,12,13,14,23,25 then :room
      when 11,20,21,22,26 then :arena
      when 9,10,16,19,27 then :outdoors
      when 15,18,24 then :sanctuary
      else :street
      end
    end

    def field_fit(id,x,y,placement=nil)
      wide,high=field_envelope(id)
      return 1.0 if wide<=2.5 && high<=2.1
      case placement
      when :altar then width,height=9.4,8.0
      when :pool then width,height=6.7,5.5
      when :ensemble then width,height=4.3,3.7
      else
        narrow,low,open,tall=FIELD_SPACE.fetch(space_for_zone)
        floor=@g.world.floor_space(x,y)
        width=narrow+(open-narrow)*floor
        height=low+(tall-low)*floor
      end
      if @g.city?
        ox,oy=City.origin(@g.zone)
        room_width=City.size(@g.zone).first
        cell_metres=41.0/53
        width=[width,[[x-ox,ox+room_width-x].min*2*cell_metres-0.5,3.2].max].min
        height=[height,[(y-oy)*cell_metres-0.5,2.75].max].min
      end
      ratio=[wide/width,high/height].max
      return 1.0 if ratio<=0.8
      # Smoothly round off near the limit. Keep one uniform transform
      # through every facing, wingbeat, attack and camera zoom.
      (1.0-0.2/(1.0+(ratio-0.8)/0.2))/ratio
    end

    def altar_mark
      x,y=City::POINT.fetch(:verdict)
      [x,y-1.45]
    end

    # The map and everyone on it use a single lens. Leave room for a large
    # partner's crown and the trainer's feet above the dialogue or battle HUD.
    def fit_field_camera(anchor)
      zoom=@g.zoom
      cell=(@g.city? ? 41.0 : 58.0)*zoom
      metre=(@g.city? ? 53.0 : 59.0)*zoom
      cue=@g.n if @scene.reel?
      change=!@framed_game.equal?(@g.world) || @framed_zone!=@g.zone || @framed_cue!=cue
      scenery=change ? [] : (@large_scenery || [])
      @large_scenery=[]
      @framed_game=@g.world; @framed_zone=@g.zone; @framed_cue=cue
      hero=@g.hero; pet=@g.pet; subjects=[[pet.field_species,pet.x,pet.y]]
      @g.near.each { |a| subjects<<[a.field_species,a.x,a.y] unless a.down }
      if @g.city? && (ally=@g.ally)
        subjects<<[ally.field_species,ally.x,ally.y]
      end
      subjects.concat(scenery)
      if @scene.reel? && !@g.house
        npc=@g.local_npc
        if !@g.battle_key && @g.waypoint && @collection['mon'].key?(npc.to_s) && (npc.to_s!=pet.id || @g.script.key=='1998')
          x,y,_,placement=story_mark(npc,*@g.waypoint)
          subjects<<[npc.to_s,x,y,field_fit(npc.to_s,x,y,placement)]
        end
      elsif @g.city? && !@g.house && @g.zone==18
        x,y=altar_mark
        subjects<<['arceus',x,y,field_fit('arceus',x,y,:altar)]
      end
      lower=@scene.mode==:dialogue ? 511.0 : H-99.0
      upper=77.0
      top=(hero.y-@g.view_y)*cell-TRAINER_METRES*metre
      bottom=(hero.y-@g.view_y)*cell+10
      lateral=(hero.x-@g.view_x).abs*cell
      large=false
      subjects.each do |id,x,y,fit|
        partner=id==pet.field_species && x==pet.x && y==pet.y
        distance=Math.hypot(x-hero.x,y-hero.y)
        next if distance>=12 && !partner
        wide,high=field_envelope(id)
        fit ||= field_fit(id,x,y)
        wide*=fit; high*=fit
        next if high*metre<H*0.33 && wide*metre<W*0.43
        large=true
        weight=partner ? 1.0 : ((12-distance)/4.0).clamp(0.0,1.0)
        ground=(y-@g.view_y)*cell
        top=[top,(ground-high*metre-18)*weight].min
        bottom=[bottom,(ground+18)*weight].max
        lateral=[lateral,((x-@g.view_x).abs*cell+wide*metre*0.5)*weight].max
      end
      wanted=large ? [1.0,(lower-upper)/[1,bottom-top].max,(W*0.5-36)/[1,lateral].max].min : 1.0
      if @g.city?
        w,h=City.size(@g.zone)
        wanted=[wanted,W/(cell*w),H/(cell*h)].max
      end
      dt=(@clock-(@framing_time || @clock)).clamp(0.0,0.12)
      @framing_time=@clock
      # Make room on the first shot. Ease back in when the subject moves away.
      @field_lens=change ? wanted : [wanted,(@field_lens || 1.0)+(wanted-(@field_lens || 1.0))*(1-Math.exp(-dt*4.5))].min
      origin=H*anchor
      if large
        lo=upper-top*@field_lens; hi=lower-bottom*@field_lens
        origin=origin.clamp(lo,[hi,lo].max)
      end
      @field_origin=change || large ? origin : (@field_origin || origin)+(origin-(@field_origin || origin))*(1-Math.exp(-dt*6))
      @anchor=@field_origin/H
      @cell=cell*@field_lens
    end

    def field_envelope(id)
      @field_envelopes||={}
      @field_envelopes[id] ||= begin
        entry=@collection['mon'].fetch(id)
        # Keep the same camera through a step, a turn or the apex of a move.
        return @field_envelopes[id]=entry['envelope'].map { |v| v*@pokemon_scale } if entry['envelope']
        wide=high=0.0
        entry.fetch('frames').each_value do |poses|
          poses.each { |_,_,w,h,unit| wide=[wide,w*unit].max; high=[high,h*unit].max }
        end
        high+=entry['rise']*0.105 if id=='arceus' || HOVER.include?(id)
        [wide*@pokemon_scale,high*@pokemon_scale]
      end
    end
  end
end
