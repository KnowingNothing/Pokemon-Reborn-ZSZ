require 'zlib'

module Azure
  class Canvas
    LIBRARY='Expedition/gallery/'
    # Airborne silhouettes stay above a footprint on the floor as wings or
    # levitation carry the body through its idle and travelling poses.
    HOVER=%w[mew celebi jirachi latias latios azelf uxie mesprit hoopa unown
             lunatone solrock magnemite magneton koffing gastly haunter
             zapdos moltres articuno lugia rayquaza yveltal].freeze
    def prepare_illustrations
      require File.expand_path('face_pose.bundle',__dir__)
      @collection=JSON.parse(File.binread(LIBRARY+'index.json'))
      @pokemon_scale=TRAINER_METRES/@collection.fetch('mon').fetch('pikachu').fetch('rise')
      @soles=JSON.parse(File.binread(LIBRARY+'soles.json'))
      @texture_index=JSON.parse(File.binread(LIBRARY+'textures.json'))
      @texture_pack=File.open(LIBRARY+'textures.pack','rb')
      @drawings={}; @upcoming={}; @art_frame=0; @texture_pixels=0
      @head_pages={}; @expressions={}
      @portrait_marks=JSON.parse(File.binread(File.join(__dir__,'portrait_eyes.json')))
      @portrait_poses={}
      @resident={6=>'dockhand',35=>'student',120=>'passenger',130=>'hiker'}
      City::CAST.each do |key,entry|
        @resident[entry[1]]=art_person(key) if entry[1]
      end
    end
    def art_person(role)
      return AVATARS[@g.avatar] if [:you,:lin].include?(role)
      return 'zel' if [:zero,:eve,:lumi].include?(role)
      return 'young_ash' if role==:boy
      if @scene && @scene.reel? && role==:ash
        reel=@g.script.key
        return 'ash_xy' if reel=='serena' || %w[2014 2015 2016].include?(reel)
        return 'ash_dp' if reel=='dawn' || %w[2007 2008 2009 2010].include?(reel)
      end
      role.to_s
    end
    def illustrated_person?(role)
      @collection['people'].key?(art_person(role))
    end
    def art_file(path)
      cached=@drawings.delete(path)
      if cached
        cached[1]=@art_frame
      else
        if (page=@texture_index[path])
          offset,bytes,w,h=page
          rgba=Zlib::Inflate.inflate(@texture_pack.pread(bytes,offset))
          bitmap=Bitmap.new(w,h)
          bitmap.raw_data=rgba
          heads=prepare_face_page(path,rgba,w)
          @head_pages[bitmap]=heads if heads
        else
          bitmap=Bitmap.new(LIBRARY+path+'.png')
        end
        @texture_pixels+=bitmap.width*bitmap.height
        @loaded_frame=@art_frame
        cached=[bitmap,@art_frame]
      end
      @drawings[path]=cached
      cached[0]
    end
    def pose_page(prefix,frame,count,slots,looping)
      page,local=frame.divmod(slots)
      # Stagger the colour and light uploads over quiet frames before a page
      # boundary. Only warm pages for actors still visible this display tick.
      left=[slots-local,count-frame].min
      if @on_ground && left<=4 && (frame+left<count || looping)
        following=frame+left==count ? 0 : page+1
        next_path=prefix+following.to_s
        @upcoming[next_path]=[@upcoming.fetch(next_path,left),left].min unless @drawings.key?(next_path)
      end
      [art_file(prefix+page.to_s),local]
    end
    def trim_illustrations
      # Directional pages keep the current pose resident even in a crowded
      # scene. Eviction follows actual GPU size, including large legendaries.
      while (@texture_pixels>32*1024*1024 || @drawings.size>100) && @drawings.first[1][1]!=@art_frame
        bitmap=@drawings.shift[1][0]
        @head_pages.delete(bitmap)
        @texture_pixels-=bitmap.width*bitmap.height
        bitmap.dispose
      end
    end
    def idle_frame(id)
      ((@clock*0.67+id.bytes.sum*0.027)%1.0*Motion::COUNTS[:idle]).floor
    end
    def greeting_frame(age)
      ((age/0.88).clamp(0.0,1.0)*(Motion::COUNTS[:greet]-1)).round
    end
    def fitted(b,x,y,maxw,maxh,z,tint=nil)
      scale=[maxw.to_f/b.width,maxh.to_f/b.height].min
      put(b,x,y,b.width*scale,b.height*scale,z,nil,tint)
    end
    def photo_person(who)
      id=art_person(who)
      b=art_file('people/'+id+'-face')
      age=@clock-@scene.changed_at
      nod=age<0.72 ? Math.sin(age*Math::PI/0.72)**2 : 0
      y=682+nod*1.7
      fitted(b,219,y,286,237,MENU+6)
      marks=@portrait_marks[id]
      return unless marks
      record,state=@portrait_poses[id] ||= [FacePose.portrait(b.raw_data,b.width,b.height,*marks.fetch('eyes')),Attention.new(id)]
      if @last_ground_frame==@art_frame
        field=@observers.find { |k,v| k.is_a?(Array) && k[1]==id && v.key }
        field=[:hero,@observers[:hero]] if id==actor_art_id(@g.hero)
      end
      gaze=field && field.last
      # On location, match the speaker's eyeline. In a cutaway, give the
      # lead and their scene partner opposite sides of the conversation.
      tx=gaze && gaze.key ? gaze.eyes_x : ([:lin,:you].include?(who) ? -0.65 : 0.65)
      ty=gaze && gaze.key ? gaze.eyes_y*0.55 : -0.16
      state.aim(@clock,tx,(ty+nod*0.20).clamp(-1,1))
      patch=expression_bitmap(record,state,false,marks['lid'] ? 0.24 : 1.0)
      left,top,w,h=record
      scale=[286.0/b.width,237.0/b.height].min
      put(patch,219+(left+w.div(2)-b.width.div(2))*scale,y+(top+h.div(2)-b.height.div(2))*scale,
          w*scale,h*scale,MENU+7)
      if marks['lid'] && state.blink>0.015
        u,v,w,h,left,top,pw,ph=marks['lid']
        sx=scale*b.width/pw;sy=scale*b.height/ph
        ink=Motion.ease([state.blink*1.22,1].min)
        put(file('Expedition/art/eyelids'),219-b.width.div(2)*scale+(left+w.div(2))*sx,
            y-b.height.div(2)*scale+(top+h.div(2))*sy,w*sx,h*sy,MENU+8,[u,v,w,h],nil,255*ink)
      end
    end
    # Project heights in metres. Named children's heights are art direction
    # for this cast. All six Lin Du outfits use the same standing reference.
    TRAINER_METRES=1.70
    CAST_METRES={'young_ash'=>1.22,'molly'=>1.25,'max'=>1.28,'sam'=>1.41,
                'ash'=>1.50,'ash_dp'=>1.50,'ash_xy'=>1.50,'misty'=>1.52,
                'dawn'=>1.49,'serena'=>1.55,'koko'=>1.48}.freeze
    def map_metre
      (@g.city? ? 53.0 : 59.0)*@g.zoom*(@field_lens || 1.0)
    end
    def field_height(id,human=false,metre=map_metre,at:nil,placement:nil)
      return CAST_METRES.fetch(id,TRAINER_METRES)*metre if human
      fit=at ? field_fit(id,*at,placement) : 1.0
      @collection['mon'].fetch(id).fetch('rise')*@pokemon_scale*fit*metre
    end
    def standing_extent(id)
      @standing_extents||={}
      @standing_extents[id] ||= begin
        entry=@collection['mon'].fetch(id)
        poses=entry['frames'].fetch('idle')
        lift=(HOVER.include?(id) || id=='arceus') ? entry['rise']*0.105 : 0.0
        [poses.map { |p| p[2]*p[4] }.max*@pokemon_scale,
         (poses.map { |p| p[3]*p[4] }.max+lift)*@pokemon_scale]
      end
    end
    def greeting_spacing(game)
      # The hand and the near edge of the companion meet after its response
      # step. Both lengths are in world units, independent of camera zoom.
      pet=game.pet
      side=@collection['mon'].fetch(pet.field_species)['frames']['idle'][Motion::COUNTS[:idle]]
      width=side[2]*side[4]*@pokemon_scale*field_fit(pet.field_species,pet.x,pet.y)
      arm=CAST_METRES.fetch(actor_art_id(game.hero),TRAINER_METRES)*0.38
      cells_per_metre=game.city? ? 53.0/41 : 59.0/58
      ((width*0.5+arm)*cells_per_metre+0.30).clamp(0.90,5.2)
    end
    def companion_spacing(game)
      return unless @g.equal?(game)
      pet=game.pet; hero=game.hero
      width,height=standing_extent(pet.field_species)
      # Pool and altar scenes put both actors on marks. On ordinary routes
      # the compact starters keep their familiar follow and encounter radius.
      staged=game.city? && [18,21].include?(game.zone)
      return if [width,height].max<3.6 && !staged
      fit=field_fit(pet.field_species,pet.x,pet.y)
      cells_per_metre=game.city? ? 53.0/41 : 59.0/58
      side=width*fit*0.5+0.63
      # A follower closer to the viewer can hide the trainer with its back.
      # Keep more room along this axis, particularly in northbound passages.
      ahead=((pet.y-hero.y)/[pet.distance(hero),0.05].max).clamp(0.0,1.0)
      front=height*fit*1.07+0.18
      ((side+[front-side,0.0].max*ahead*ahead)*cells_per_metre).clamp(1.5,4.6)
    end
    def actor_art_id(a)
      if a.side==:trainer
        return art_person(@g.role) if @scene.reel?
        return @resident.fetch(111) if @g.city? && @g.second_voice?
        return AVATARS[@g.avatar]
      end
      a.field_species
    end
    def actor_height(a,metre=map_metre)
      field_height(actor_art_id(a),a.side==:trainer,metre,at:[a.x,a.y])
    end
    def party_bounds
      return @party_bounds if @bounds_frame==@art_frame
      @bounds_frame=@art_frame
      @party_bounds=[@g.hero,@g.pet].sort_by(&:y).reverse.map do |a|
        body=actor_height(a)
        if a==@g.hero
          wide=body*0.68; tall=body
        else
          id=a.field_species
          w,h=standing_extent(id)
          scale=body/field_height(id,false,1.0)
          wide=w*scale; tall=h*scale
        end
        x=sx(a.x); y=sy(a.y)
        [x-wide*0.5,y-tall,x+wide*0.5,y]
      end
    end
    def mon_bounds(id,dir,clip,frame,height)
      entry=@collection['mon'].fetch(id)
      index=dir*Motion::COUNTS.fetch(clip)+frame
      left,top,w,h,unit=entry['frames'].fetch(clip.to_s).fetch(index)
      unit*=height/entry.fetch('rise')
      rest=entry['rect'][dir]
      sole=@soles['mon'][id][clip.to_s][index]
      [(left-rest[0]-rest[2]*0.5)*unit,(top-sole)*unit-shadow_lift(id,height),w*unit,h*unit]
    end
    def shadow_lift(id,height)
      return 0.0 unless id=='arceus' || HOVER.include?(id)
      height*(0.081+Math.sin(@now*2.65+id.bytes.sum)*0.023)
    end
    def field_art(id,human,dir,frame,x,y,height,z,alpha=255,clip=:idle)
      kind=human ? 'people' : 'mon'
      entry=@collection[kind].fetch(id)
      d=human ? [0,1,1,2].fetch(dir) : dir
      frame=idle_frame(id) if frame.nil?
      w,h=entry.values_at('w','h')
      return if alpha<=0
      if @on_ground && !human && !@field_actor && @large_scenery && clip==:idle && height>H*0.17
        wx,wy=world_point(x,y)
        @large_scenery<<[id,wx,wy,height/field_height(id)]
      end
      look=observe_field(id,human,x,y,height/map_metre,dir) if @on_ground && @next_cast
      count=Motion::COUNTS.fetch(clip)
      frame%=count; index=d*count+frame
      if human
        vertical=height.to_f/entry.fetch('stand').fetch(d)
        scale=vertical/(@on_ground ? 0.94 : 1.0)
        mid=w*0.5; foot=entry.fetch('anchor')
      else
        left,_,width,_=entry.fetch('rect').fetch(d)
        mid=left+width*0.5
        pose=entry.fetch('frames').fetch(clip.to_s).fetch(index)
        # Metres per source pixel include the offline lens of this exact cel.
        # Turning and stretching no longer resize the entire creature.
        scale=vertical=height/entry.fetch('rise')*pose[4]
        foot=pose[1]+pose[3]
      end
      if @on_ground
        foot=@soles.fetch(kind).fetch(id).fetch(clip.to_s).fetch(index)
        ax,ay,lift=@actor_feet || [x,y,0.0]
        drift=human ? 0.0 : shadow_lift(id,height)
        y-=drift; lift+=drift
      end
      cx=x+(w*0.5-mid)*scale; cy=y+(h*0.5-foot)*vertical
      # The body, two slopes and four projected silhouettes for this facing
      # arrive in one bounded texture page. Combat never opens a whole atlas.
      slots=@collection.fetch('page_frames')
      looping=[:idle,:walk,:run].include?(clip)
      b,local=pose_page("rig/#{kind}/#{id}/#{clip}-#{d}-",frame,count,slots,looping)
      region=[local*w,0,w,h]
      body_bitmap=b; body_region=region
      body_x=cx; body_y=cy; body_w=w*scale; body_h=h*vertical
      unless human
        detail=entry.fetch('detail')
        high,i=frame.divmod(detail['perPage'])
        left,top,wide,high_rows=detail['pages'].fetch(clip.to_s)[d][high]
        k=w.to_f/detail['side']
        body_x=cx+((left+wide*0.5)*k-w*0.5)*scale
        body_y=cy+((top+high_rows*0.5)*k-h*0.5)*vertical
        body_w=wide*k*scale;body_h=high_rows*k*vertical
        body_region=[i*wide,0,wide,high_rows]
        body_bitmap,_=pose_page("detail/#{id}/#{clip}-#{d}-",frame,count,detail['perPage'],looping)
      end
      mirror=human && dir==2
      if @on_ground
        tone,tint,luma=foot_light(ax,ay)
        floor_projection(b,entry,local,mirror,mid,foot,height,ax,ay,scale,lift,luma,alpha)
        floor_reflection(b,region,mirror,cx,foot,ay,scale,vertical,lift,alpha)
      end
      record=look && @head_pages.fetch(b).fetch(local)
      if record
        sprite=draw_human_pose(b,region,record,look,mirror,cx,cy,w,h,scale,vertical,z,alpha,tone)
      else
        if @g.contours
          outline=put(body_bitmap,body_x+0.45,body_y+0.70,body_w,body_h,z-1,body_region,0x122435,alpha*0.56)
          outline.mirror=mirror
        end
        sprite=put(body_bitmap,body_x,body_y,body_w,body_h,z,body_region,nil,alpha)
        sprite.mirror=mirror
      end
      if @on_ground
        sprite.tone.set(*tone,0)
        # These masks contain fabric folds and silhouette normals from the
        # current pose. Flipping the drawing also reverses its light normals.
        right=(@sun.dx<0) != mirror
        cut=record ? (record[1]+record[3]+1)/2 : 0
        normal=[local*w/2+(right ? b.width/2 : 0),h+cut,w/2,h/2-cut]
        light=put(b,cx,cy+cut*vertical,w*scale,(h-2*cut)*vertical,z+1,normal,@sun.key,alpha*@sun.key_strength)
        light.mirror=mirror
        # Two soft bands of reflected ground colour along shoes, legs and paws.
        base=foot.round.clamp(1,h); band=[2,(height/vertical*0.13).round].max
        2.times do |i|
          last=base-i*band; break if last<=0
          n=[band,last].min; row=last-n
          glow=put(b,cx,y+(row+n*0.5-foot)*vertical,w*scale,n*vertical,z+1,
                   [region[0],region[1]+row,w,n],tint,alpha*(i==0 ? 0.104 : 0.044))
          glow.mirror=mirror
        end
      end
      sprite
    end
    def person(who,x,y,h,z,dir=0,frame=nil,clip=:idle)
      if frame.nil? && speaking?(who)
        age=@clock-@scene.changed_at
        clip=:greet
        frame=greeting_frame(age)
      end
      field_art(art_person(who),true,dir,frame,x,y,h,z,255,clip)
    end
    def speaking?(who)
      @scene.mode==:dialogue && @scene.lines && @scene.lines[@scene.page][0]==who && @clock-@scene.changed_at<0.9
    end
    def field_mon(id,x,y,z,dir=0,placement=nil)
      key=id==:copy ? 'meowth' : id.to_s
      h=field_height(key,at:world_point(x,y),placement:placement)
      field_art(key,false,dir,nil,x,y,h,z)
    end
    def mon_art(id,x,y,h,z)
      id=id==:copy ? 'meowth' : id.to_s
      fitted(art_file('plates/'+id),x,y,h*1.28,h,z)
    end
    def walker(name,dir,frame,x,y,metre,z,alpha=255,clip=nil)
      unless clip
        clip=frame && frame>0 ? :walk : :idle
        frame=nil if clip==:idle
      end
      if name.start_with?('pkmn_')
        id=name.delete_prefix('pkmn_')
        field_art(id,false,dir,frame,x,y,field_height(id,false,metre,at:world_point(x,y)),z,alpha,clip)
      else
        id=name.start_with?('trchar') ? @resident.fetch(name[6..-1].to_i) : name.delete_suffix('_walk')
        field_art(id,true,dir,frame,x,y,field_height(id,true,metre),z,alpha,clip)
      end
    end
    # Title and story covers show a pair sharing one floor and one camera.
    # Fit the complete pair, even when a legendary stretches across the panel.
    def paired_figures(role,species,x,y,width,height,z)
      id=art_person(role); mon=species.to_s=='copy' ? 'meowth' : species.to_s
      human=@collection['people'].fetch(id); animal=@collection['mon'].fetch(mon)
      hm=field_height(id,true,1.0); pm=field_height(mon,false,1.0)
      hw=human['rect'][1][2]*hm/human['stand'][1]
      count=Motion::COUNTS.fetch(:idle)
      poses=animal['frames']['idle'].slice(count,count)
      pw=poses.map { |p| p[2]*p[4] }.max*@pokemon_scale
      ph=poses.map { |p| p[3]*p[4] }.max*@pokemon_scale
      gap=0.38
      unit=[height/[hm,ph].max,width/(hw+gap+pw)].min
      left=x-(hw+gap+pw)*unit/2
      hx=left+hw*unit/2; px=left+(hw+gap+pw/2)*unit
      mark(:disc,hx,y,hw*unit*0.75,hm*unit*0.075,INK,z-1,130)
      mark(:disc,px,y,pw*unit*0.70,pm*unit*0.09,INK,z-1,130)
      person(role,hx,y,hm*unit,z,2)
      field_art(mon,false,1,nil,px,y,pm*unit,z)
    end
    def icon(id,x,y,d,z,hidden=false)
      if id.start_with?('item')
        put(file('Graphics/Icons/'+id),x,y,d,d,z,[0,0,48,48])
      else
        fitted(art_file('icons/'+id),x,y,d*0.90,d*0.88,z,hidden ? 0x577478 : nil)
      end
    end
  end
end
