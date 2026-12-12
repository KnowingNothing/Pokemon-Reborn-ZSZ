require 'json'

module Azure
  # Fractions of two neighbouring 3D poses can be mixed across actions. A new
  # interruption begins at the currently displayed mixture, including mid-turn.
  class MeshMotion
    def self.layout(path)
      counts=JSON.parse(File.read(File.join(__dir__,path)),symbolize_names:true).freeze
      start={}; offset=0
      counts.each { |clip,n| start[clip]=offset; offset+=n }
      [counts,start.freeze]
    end
    CREATURE=layout('mesh_clips.json')
    TRAINER=layout('trainer_clips.json')
    def initialize(human=false)
      @counts,@start=human ? TRAINER : CREATURE
    end
    LOOP=[:idle,:walk,:run,:sit,:kneel].freeze
    YAW=[0.0,-Math::PI/2,Math::PI/2,Math::PI].freeze
    attr_reader :yaw,:bank

    def update(time,heading,clip,phase,air)
      dt=@time ? (time-@time).clamp(0.0,0.1) : 0.0
      if @time.nil? || time<@time || time-@time>0.3
        @yaw=heading; @spin=@bank=0.0; @mix={clip=>[phase,1.0]}; @clip=clip; @from={}
      end
      @time=time
      delta=Math.atan2(Math.sin(heading-@yaw),Math.cos(heading-@yaw))
      delta=Math::PI*(@spin<0 ? -1 : 1) if (delta.abs-Math::PI).abs<0.0001
      aiming=Motion::MOVES.include?(clip)
      turn=delta*(1-Math.exp(-dt*(aiming ? 29 : 16)))
      limit=(aiming ? 29 : 12)*dt
      turn=turn.clamp(-limit,limit)
      @yaw=Math.atan2(Math.sin(@yaw+turn),Math.cos(@yaw+turn))
      if dt>0
        @spin=turn/dt
        lean=(@spin*(air ? 0.013 : 0.005)).clamp(-0.13,0.13)
        @bank+=(lean-@bank)*(1-Math.exp(-dt*10))
      end
      if @clip!=clip
        @from=@mix.reject { |k,_| k==clip }.sort_by { |_,v| -v[1] }.first(3).to_h
        @changed=time; @clip=clip
      end
      rate=@from.empty? ? 1.0 : Motion.ease((time-@changed)/(aiming || clip==:hurt ? 0.075 : 0.14))
      @mix={}; carry=0.0
      @from.each do |k,(p,weight)|
        w=weight*(1-rate); next if w<0.0001
        @mix[k]=[p,w]; carry+=w
      end
      @from.clear if rate>=1
      @mix[clip]=[phase,1-carry]
      keys=Hash.new(0.0)
      @mix.each do |k,(p,w)|
        looped=LOOP.include?(k); n=@counts.fetch(k)
        frame=looped ? (p%1)*n : p.clamp(0.0,1.0)*(n-1)
        i=frame.floor; f=frame-i; offset=@start.fetch(k)
        keys[offset+i]+=w*(1-f)
        keys[offset+(looped ? (i+1)%n : [i+1,n-1].min)]+=w*f
      end
      keys.delete_if { |_,w| w<=0.00001 }
      [keys.size,*keys.flatten]
    end
  end

  class Canvas
    MeshFigure=Struct.new(:motion,:bitmap,:last,:world_x,:world_y,:wetness,:sample_time)
    def prepare_field_meshes
      require File.expand_path('field_mesh.bundle',__dir__)
      AzureFieldMesh.start(File.binread(File.join(__dir__,'field_mesh.metal')))
      @mesh_figures={}; @mesh_serial=0
    end

    def trim_field_meshes(all=false)
      @mesh_figures.delete_if do |_,f|
        next false unless all || @art_frame-f.last>12
        f.bitmap.dispose if f.bitmap
        true
      end
      AzureFieldMesh.clear if all
    end

    def mesh_figure(id,x,y,human)
      key=[@g,id,@field_actor]
      unless @field_actor
        # Story witnesses and effect doubles can share a species. Match each
        # independently, including a walker advancing between adjacent cells.
        wx,wy=world_point(x,y)
        found=@mesh_figures.find { |k,f| k[0].equal?(@g) && k[1]==id && k[2]==:extra && f.last==@art_frame-1 &&
                                      (wx-f.world_x).abs<1.2 && (wy-f.world_y).abs<1.2 }
        key=found ? found[0] : [@g,id,:extra,@mesh_serial+=1]
      end
      f=@mesh_figures[key] ||= MeshFigure.new(MeshMotion.new(human))
      f.world_x=wx; f.world_y=wy; f.last=@art_frame
      f
    end

    def mesh_surface(figure,key,id,human,height,yaw,bank,poses,sun,look=nil)
      bitmap=figure.bitmap
      tilt=human ? 0.18 : (id=='arceus' ? 0.26 : 0.42)
      density=height*PIXELS
      view=[yaw,tilt,bank,density,sun.dx,sun.dy,bitmap ? bitmap.width : 0,bitmap ? bitmap.height : 0,human ? 1 : 0]
      if human
        # Attention is expressed in screen axes. Rotate around the local neck
        # so that a companion on the right attracts a rear-facing gaze too.
        turn=look ? look.head_x*Math.cos(yaw)*0.37 : 0.0
        nod=look ? look.head_y*0.14 : 0.0
        view.concat([turn,nod,1-@collection['people'][id]['head'],look ? look.eyes_x : 0.0,
                     look ? look.eyes_y : 0.0,look ? look.blink : 0.0])
      end
      view<<(human || !@field_actor ? (@clock || 0.0) : @now)
      unless human
        left=@field_actor && @field_actor.aqua_until ? @field_actor.aqua_until-@now : 0
        a=@field_actor
        wet=a && (@g.world.wet?(a.x,a.y) || left>0 ||
                  @g.ground.any? { |g| g[:type]==:water && a.at(g[:x],g[:y])<g[:rad] })
        stamp=@now || 0.0
        dt=figure.sample_time ? (stamp-figure.sample_time).clamp(0.0,0.12) : 0.0
        figure.sample_time=stamp
        target=wet ? 1.0 : 0.0
        figure.wetness=figure.wetness.nil? ? target : target+(figure.wetness-target)*Math.exp(-dt*(wet ? 5.8 : 1.5))
        dim=@g && @g.city? ? !@g.morning? : (sun.equal?(SUN[:woods]) || sun.equal?(SUN[:hall]))
        view.concat([left.clamp(0.0,1.0),a ? a.expression(:joy,@now) : 0.0,
                     a ? a.expression(:alarm,@now) : 0.0,a ? a.expression(:effort,@now) : 0.0,
                     a ? a.stride_energy(@now) : 0.0,figure.wetness,dim ? 1.0 : 0.0,id.bytes.sum*0.073,a ? a.hp.to_f/a.max : 1.0])

      end
      data,w,h,res,l,t,bw,bh,sl,st,sw,sh=AzureFieldMesh.draw(LIBRARY+'models/'+key,poses,view)
      if !bitmap || bitmap.width!=w || bitmap.height!=h
        bitmap.dispose if bitmap
        figure.bitmap=bitmap=Bitmap.new(w,h)
      end
      bitmap.raw_data=data
      @mesh_density=res
      [bitmap,height/res,l,t,bw,bh,sl,st,sw,sh]
    end

    def book_partner(id,dir,x,y,height,z,alpha)
      figure=@mesh_figures[[:book,id]] ||= MeshFigure.new(MeshMotion.new)
      figure.last=@art_frame
      yaw=MeshMotion::YAW.fetch(dir)
      pose=figure.motion.update(@clock,yaw,:idle,(@clock*0.67)%1.0,HOVER.include?(id))
      bmp,unit,l,t,w,h=mesh_surface(figure,id,id,false,height,yaw,0.0,pose,SUN[:stone])
      y-=shadow_lift(id,height)
      put(bmp,x+(l+w/2.0)*unit,y+(t+h/2.0)*unit,w*unit,h*unit,z,[0,0,w,h],nil,alpha)
    end

    # The pivot is the planted sole (or the point directly underneath a
    # hovering body). Cast shadows, lunges and airborne poses use a separate offset.
    def contact_shadow(x,y,height,width,z,alpha=255)
      span=(width*0.64).clamp(height*0.33,height*1.08)
      mark(:disc,x,y,span,(span*0.34).clamp(height*0.085,height*0.2),0x0f1423,z,(115*alpha/255.0).round)
    end

    def model_preview(id,human,x,y,height,z)
      key=human ? "trainer-#{id}" : id
      figure=@mesh_figures[[:preview,key]] ||= MeshFigure.new(MeshMotion.new(human))
      figure.last=@art_frame
      yaw=@scene.model_yaw
      poses=figure.motion.update(@clock,yaw,:idle,(@clock*0.67)%1,false)
      unless human
        w,h=standing_extent(id)
        height*=field_height(id,false,1.0)/[h,w*0.65].max
      end
      bmp,unit,l,t,w,h=mesh_surface(figure,key,id,human,height,yaw,0.0,poses,SUN[:stone])
      # Centre the stage on the same floor pivot throughout the rotation.
      cx=x+(l+w/2)*unit; cy=y+(t+h/2)*unit
      contact_shadow(x,y,height,w*unit,z-1)
      put(bmp,cx,cy,w*unit,h*unit,z,[0,0,w,h])
    end

    def mesh_art(id,human,dir,frame,x,y,height,z,alpha,clip,look)
      key=human ? "trainer-#{id}" : id
      figure=mesh_figure(key,x,y,human)
      time=@attention_time || @now
      phase=if @field_actor
              @mesh_phase
            elsif clip==:idle
              (time*0.67+id.bytes.sum*0.027)%1
            else
              (frame || 0).to_f/(Motion::COUNTS.fetch(clip)-1)
            end
      heading=@field_actor ? @field_actor.heading : (@mesh_heading || MeshMotion::YAW.fetch(dir))
      if id=='quilava' && @field_actor && [:idle,:hurt].include?(clip)
        heading+=Math::PI*@field_actor.expression(:alarm,@now)
      end
      if human && !@field_actor && clip==:idle
        wx,wy=world_point(x,y); hero=@g.hero
        if hero.at(wx,wy).between?(0.15,3.1) && @g.world.sight?(wx,wy,hero)
          heading=Math.atan2(hero.x-wx,hero.y-wy)
        end
      end
      motion=figure.motion
      poses=motion.update(time,heading,clip,phase,HOVER.include?(id))
      ax,ay,lift=@actor_feet || [x,y,0.0]
      hover=shadow_lift(id,height); y-=hover; lift+=hover
      tone,_,luma=foot_light(ax,ay)
      bitmap,unit,l,t,bw,bh,sl,st,sw,sh=mesh_surface(figure,key,id,human,height,motion.yaw,motion.bank,poses,@sun,look)
      body=[0,0,bw,bh];cx=x+(l+bw/2)*unit;cy=y+(t+bh/2)*unit
      contact=@sun.density*alpha/255.0; gap=(lift/height).clamp(0.0,0.65)
      # Do not pump the contact ellipse with the animated bounding box.
      span=human ? height*0.62 : height*standing_extent(id).first/field_height(id,false,1.0)
      contact_shadow(ax,ay,height,span,956,alpha)
      shade=unit*2
      put(bitmap,ax+(sl+sw/2)*shade+@sun.dx*lift,ay+(st+sh/2)*shade+@sun.dy*lift,
          sw*shade,sh*shade,755,[0,bh+2,sw,sh],nil,contact*(1-gap*0.55)*(1+(luma-120)*0.0012))
      floor_reflection(bitmap,body,false,cx,-t,ay,unit,unit,lift,alpha)
      if @g.contours
        [[-1,0],[1,0],[0,-1],[0,1]].each { |dx,dy| put(bitmap,cx+dx,cy+dy,bw*unit,bh*unit,z-1,body,0x1a1c2c,alpha) }
      end
      sprite=put(bitmap,cx,cy,bw*unit,bh*unit,z,body,nil,alpha)
      sprite.tone.set(*tone,0)
      sprite
    end
  end
end
