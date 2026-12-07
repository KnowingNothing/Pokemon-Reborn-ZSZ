require_relative 'attention'

module Azure
  class Canvas
    def start_attention
      @last_ground_frame=@art_frame
      if !@attention_game.equal?(@g) || @attention_zone!=@g.zone
        @attention_game=@g; @attention_zone=@g.zone
        @observers={}; @field_cast={}; @landmarks=[]; @survey_at=-1
        @voice=@addressee=nil
      end
      @next_cast={}
      @attention_time||=0.0
      if [:play,:dialogue].include?(@scene.mode)
        @attention_time+=(@clock-(@last_field_clock || @clock)).clamp(0.0,0.1)
      end
      @last_field_clock=@clock
      speaker=@scene.mode==:dialogue && @scene.lines && @scene.lines[@scene.page][0]
      @speaker_art=speaker && art_person(speaker)
      hero_id=actor_art_id(@g.hero)
      hero_speaks=speaker && ([:you,:lin].include?(speaker) || @speaker_art==hero_id)
      voice=hero_speaks ? :hero : @speaker_art
      if @voice!=voice
        @addressee=voice && @voice
        @voice=voice
      end
      hero=@g.hero; pet=@g.pet
      guiding=@g.time<@g.manual || (@g.post && pet.at(*@g.post)>0.2)
      engaged=@g.greeting || guiding
      partner_priority=@g.greeting ? 13 : (guiding ? 9 : 3.7)
      @subjects=[Attention::Target.new(:hero,hero.x,hero.y,person_eye_height(hero_id,CAST_METRES.fetch(hero_id,TRAINER_METRES)),
                                      hero_speaks ? 15 : 4.3,hero_speaks ? 12 : 4.1,!hero_speaks,hero_speaks),
                 Attention::Target.new(:partner,pet.x,pet.y,mon_eye_height(pet.field_species),
                                      partner_priority,engaged ? 9 : 3.6,!engaged)]
      alert=nil
      order=@g.windups.first
      @monsters.each do |a|
        next if a.down
        weight=if a.cast
          alert=a.object_id; 19
        elsif a.equal?(@g.locked) || (order && a.equal?(order[:target]))
          12
        elsif a.aggro
          10
        else
          4.7
        end
        @subjects<<Attention::Target.new(a,a.x,a.y,mon_eye_height(a.field_species),weight,
                                         weight>5 ? 11 : 4.3,weight<5)
      end
      if @attention_time<@survey_at-0.5 || @attention_time>=@survey_at
        @landmarks=nearby_landmarks(hero.x,hero.y)
        @survey_at=@attention_time+0.24
      end
      @subjects.concat(@landmarks)
      @field_cast.each_value do |t|
        talking=t.key[1]==@speaker_art
        @subjects<<Attention::Target.new(t.key,t.x,t.y,t.height,talking ? 15 : t.priority,
                                         talking ? 13 : t.radius,!talking,talking)
      end
      @attention_cue=[speaker,@g.locked&.object_id,alert,order && order[:at],!!@g.greeting,!!guiding]
    end

    def finish_attention
      @field_cast=@next_cast if @next_cast
      @observers&.delete_if { |_,s| s.last_seen && (@attention_time-s.last_seen).abs>3 }
    end

    def mon_eye_height(id)
      @collection['mon'].fetch(id).fetch('rise')*0.82
    end

    def nearby_landmarks(x,y)
      list=[]
      if @g.city?
        unless @scene.reel?
          @g.sites.each do |id|
            next if @g.done?(@g.landmark_id(id))
            px,py=City::POINT.fetch(id)
            next if (px-x).abs>9 || (py-y).abs>9
            list<<Attention::Target.new([:site,id],px,py,0.75,6.2,4.3,true)
          end
        end
      else
        @g.world.each_prop(x,y,9) do |px,py,i|
          next unless [6,9,10,14,15].include?(i)
          next if i==14 && @g.opened.include?(py*@g.world.width+px)
          list<<Attention::Target.new([:prop,px,py],px,py,i==14 ? 0.40 : HEIGHTS[i]*0.76,
                                      i==14 ? 7.6 : 6.3,i==10 ? 6.5 : 4.3,true)
        end
      end
      list
    end

    # Register the places where the game actually drew people and story
    # Pokémon, including camera-adjusted staging in the film memories.
    def person_eye_height(id,metres)
      metres*(1-@collection.fetch('people').fetch(id).fetch('head')*0.66)
    end

    def observe_field(id,human,x,y,metres,dir)
      wx,wy=world_point(x,y)
      hero=human && @field_actor.equal?(@g.hero)
      if !@field_actor
        # A moving escort keeps her identity as a walker. Extras sharing a
        # sprite each keep their own clock and are addressed by their floor mark.
        key=if @citizen_mark
          [:cast,id,*@citizen_mark]
        elsif @g.respond_to?(:escort) && id=='luo' && @g.escort && @g.escort.at(wx,wy)<0.4
          [:cast,id,:escort]
        else
          [:cast,id,wx.round,wy.round]
        end
        @next_cast[key]=Attention::Target.new(key,wx,wy,(human ? person_eye_height(id,metres) : metres*0.82),
                                              human ? 4.6 : 6.6,human ? 4.4 : 7.0,true)
      end
      return unless human
      key=:hero if hero
      key||=[:cast,id,wx.round,wy.round]
      eye_height=person_eye_height(id,metres)
      if @field_actor
        wx=@field_actor.x; wy=@field_actor.y
      end
      state=@observers[key] ||= Attention.new(key)
      subjects=@subjects
      if @voice && (hero ? @voice==:hero : @voice==id)
        listener=subjects.find { |s| s.key.is_a?(Array) && s.key[1]==@addressee }
        listener||=hero ? nil : subjects.first
        if listener
          t=listener.dup; t.priority=14; t.fleeting=false; t.radius=13; t.audible=true
          subjects=[t]+subjects.reject { |s| s.key==t.key }
        end
      end
      state.tick(@attention_time,@attention_cue,wx,wy,eye_height,dir,subjects,@g.world)
    end

    def prepare_face_page(path,rgba,page_width)
      return unless path.start_with?('rig/people/')
      _,_,id,leaf=path.split('/')
      d=leaf.split('-')[1].to_i
      entry=@collection['people'].fetch(id); w,h=entry.values_at('w','h')
      # A hat or dark glasses stay intact. Brock's resting eyes are drawn shut.
      facing=%w[brock brock_dp fern].include?(id) ? 3 : d
      head=entry.fetch('stand')[d]*entry.fetch('head')
      (page_width/w).times.map { |i| FacePose.prepare(rgba,page_width,i*w,w,h,head,facing) }
    end

    def expression_bitmap(record,state,mirror,lid_travel=0.60)
      _,_,w,h,patch=record
      sign=mirror ? -1 : 1
      params=[state.head_x*sign,state.head_y,state.eyes_x*sign,state.eyes_y,state.blink*lid_travel].map { |v| (v*40).round }
      entry=@expressions[[state,w,h]] ||= [Bitmap.new(w,h),nil,nil,0]
      if !entry[1].equal?(patch) || entry[2]!=params
        entry[0].raw_data=FacePose.render(patch,*params.map { |v| v/40.0 })
        entry[1]=patch; entry[2]=params
      end
      entry[3]=@art_frame
      entry[0]
    end

    def draw_human_pose(bitmap,region,record,state,mirror,cx,cy,w,h,scale,vertical,z,alpha,tone)
      left,top,cw,ch=record
      cut=top+ch
      hx=cx+((mirror ? w-left-cw : left)+cw.div(2)-w.div(2))*scale
      hy=cy+(top+ch.div(2)-h.div(2))*vertical
      by=cy+(cut+(h-cut).div(2)-h.div(2))*vertical
      rect=[region[0],cut,w,h-cut]
      head=expression_bitmap(record,state,mirror)
      if @g.contours
        put(bitmap,cx+0.45,by+0.70,w*scale,(h-cut)*vertical,z-1,rect,0x122435,alpha*0.56).mirror=mirror
        put(head,hx+0.45,hy+0.70,cw*scale,ch*vertical,z-1,nil,0x122435,alpha*0.56).mirror=mirror
      end
      body=put(bitmap,cx,by,w*scale,(h-cut)*vertical,z,rect,nil,alpha)
      body.mirror=mirror
      face=put(head,hx,hy,cw*scale,ch*vertical,z,nil,nil,alpha)
      face.mirror=mirror;face.tone.set(*tone,0)
      @rendered_head=face
      body
    end
  end
end
