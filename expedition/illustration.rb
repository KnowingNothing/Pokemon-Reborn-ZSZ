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
      @collection=JSON.parse(File.binread(LIBRARY+'index.json'))
      @soles=JSON.parse(File.binread(LIBRARY+'soles.json'))
      @texture_index=JSON.parse(File.binread(LIBRARY+'textures.json'))
      @texture_pack=File.open(LIBRARY+'textures.pack','rb')
      @drawings={}; @upcoming={}; @art_frame=0; @texture_pixels=0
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
      b=art_file('people/'+art_person(who)+'-face')
      fitted(b,219,682,286,237,MENU+6)
    end
    # Project heights in metres. Named children's heights are art direction
    # for this cast. All six Lin Du outfits use the same standing reference.
    TRAINER_METRES=1.70
    CAST_METRES={'young_ash'=>1.22,'molly'=>1.25,'max'=>1.28,'sam'=>1.41,
                'ash'=>1.50,'ash_dp'=>1.50,'ash_xy'=>1.50,'misty'=>1.52,
                'dawn'=>1.49,'serena'=>1.55,'koko'=>1.48}.freeze
    def map_metre
      (@g.city? ? 53.0 : 59.0)*@g.zoom
    end
    def field_height(id,human=false,metre=map_metre)
      metres=human ? CAST_METRES.fetch(id,TRAINER_METRES) : @collection['mon'].fetch(id).fetch('rise')
      metres*metre
    end
    def actor_art_id(a)
      if a.side==:trainer
        return art_person(@g.role) if @scene.reel?
        return @resident.fetch(111) if @g.city? && @g.second_voice?
        return AVATARS[@g.avatar]
      end
      a.field_species
    end
    def actor_height(a)
      field_height(actor_art_id(a),a.side==:trainer)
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
      if @g.contours
        outline=put(body_bitmap,body_x+0.45,body_y+0.70,body_w,body_h,z-1,body_region,0x122435,alpha*0.56)
        outline.mirror=mirror
      end
      sprite=put(body_bitmap,body_x,body_y,body_w,body_h,z,body_region,nil,alpha)
      sprite.mirror=mirror
      if @on_ground
        sprite.tone.set(*tone,0)
        # These masks contain fabric folds and silhouette normals from the
        # current pose. Flipping the drawing also reverses its light normals.
        right=(@sun.dx<0) != mirror
        normal=[local*w/2+(right ? b.width/2 : 0),h,w/2,h/2]
        light=put(b,cx,cy,w*scale,h*vertical,z+1,normal,@sun.key,alpha*@sun.key_strength)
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
    def field_mon(id,x,y,z,dir=0)
      key=id==:copy ? 'meowth' : id.to_s
      field_art(key,false,dir,nil,x,y,field_height(key),z)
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
        field_art(id,false,dir,frame,x,y,field_height(id,false,metre),z,alpha,clip)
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
      hm=field_height(id,true,1.0); pm=animal['rise']
      hw=human['rect'][1][2]*hm/human['stand'][1]
      count=Motion::COUNTS.fetch(:idle)
      poses=animal['frames']['idle'].slice(count,count)
      pw=poses.map { |p| p[2]*p[4] }.max
      ph=poses.map { |p| p[3]*p[4] }.max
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
