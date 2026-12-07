module Azure
  class Canvas
    # The map and everyone on it use a single lens. Leave room for a large
    # partner's crown and the trainer's feet above the dialogue or battle HUD.
    def fit_field_camera(anchor)
      zoom=@g.zoom
      cell=(@g.city? ? 41.0 : 58.0)*zoom
      metre=(@g.city? ? 53.0 : 59.0)*zoom
      change=!@framed_game.equal?(@g) || @framed_zone!=@g.zone
      scenery=change ? [] : (@large_scenery || [])
      @large_scenery=[]
      @framed_game=@g; @framed_zone=@g.zone
      hero=@g.hero; pet=@g.pet; subjects=[[pet.field_species,pet.x,pet.y]]
      @g.near.each { |a| subjects<<[a.field_species,a.x,a.y] unless a.down }
      subjects.concat(scenery)
      if @scene.reel?
        if @g.waypoint && @collection['mon'].key?(@g.cue.npc.to_s)
          x,y=@g.waypoint
          subjects<<[@g.cue.npc.to_s,x,y-2.28]
        end
      elsif @g.city? && @g.zone==18
        x,y=City::POINT.fetch(:verdict)
        subjects<<['arceus',x,y]
      end
      lower=@scene.mode==:dialogue ? 511.0 : H-99.0
      upper=77.0
      top=(hero.y-@g.view_y)*cell-TRAINER_METRES*metre
      bottom=(hero.y-@g.view_y)*cell+10
      lateral=(hero.x-@g.view_x).abs*cell
      large=false
      subjects.each do |id,x,y|
        partner=id==pet.field_species && x==pet.x && y==pet.y
        distance=Math.hypot(x-hero.x,y-hero.y)
        next if distance>=12 && !partner
        wide,high=field_envelope(id)
        next if high*metre<H*0.33 && wide*metre<W*0.43
        large=true
        weight=partner ? 1.0 : ((12-distance)/4.0).clamp(0.0,1.0)
        ground=(y-@g.view_y)*cell
        top=[top,(ground-high*metre-18)*weight].min
        bottom=[bottom,(ground+18)*weight].max
        lateral=[lateral,((x-@g.view_x).abs*cell+wide*metre*0.5)*weight].max
      end
      wanted=large ? [1.0,(lower-upper)/[1,bottom-top].max,(W*0.5-36)/[1,lateral].max].min : 1.0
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
      @wide_field=large && (@field_lens<0.995 || (@field_origin-H*anchor).abs>1)
      @anchor=@field_origin/H
      @cell=cell*@field_lens
    end

    def field_envelope(id)
      @field_envelopes||={}
      @field_envelopes[id] ||= begin
        entry=@collection['mon'].fetch(id)
        # Keep the same camera through a step, a turn or the apex of a move.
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
