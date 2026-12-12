module Azure
  class Canvas
    def structure(key,x,y,unit,z,yaw=0,opening=0)
      @architecture ||= {}
      # Interior furnishings never change shape. Exterior leaves rotate about
      # their hinges during the confirmed entry animation.
      frame=opening.clamp(0.0,4.0)
      scale=(unit*PIXELS).round.clamp(1,2400)
      bucket=(yaw*100).round
      cache=[key,scale,bucket,(frame*4).round]
      entry=@architecture.delete(cache)
      unless entry
        phase=cache[3]/4.0;i=phase.floor;f=phase-i
        poses=f==0 ? [1,i,1.0] : [2,i,1-f,i+1,f]
        raw,w,h,res,l,t,bw,bh,sl,st,sw,sh=AzureFieldMesh.draw('Expedition/structures/'+key,poses,[bucket/100.0,0.59,0,scale,0.35,0.21,0,0,0])
        bmp=Bitmap.new(w,h);bmp.raw_data=raw
        entry=[bmp,res,l,t,bw,bh,sl,st,sw,sh]
      end
      @architecture[cache]=entry
      bmp,res,l,t,bw,bh,sl,st,sw,sh=entry;factor=unit/res
      if key.start_with?('inside-') && !key.start_with?('inside-room-')
        put(bmp,x+(sl+sw/2)*factor*2,y+(st+sh/2)*factor*2,sw*factor*2,sh*factor*2,4,[0,bh+2,sw,sh],0x171720,83)
      end
      put(bmp,x+(l+bw/2)*factor,y+(t+bh/2)*factor,bw*factor,bh*factor,z,[0,0,bw,bh])
    end
    def door_target(home,x,y,w,h,z)
      # Match the hinged leaves' projection in build_structures.py.
      half,tall=City.door_size(w,h)
      button([:home_door,home.id],x-half,y-tall,2*half,tall,nil,z+7)
    end
    def street_houses
      house=@scene.entering_home || @clickable_home
      return unless house && house.zone==@g.zone
      scale=City.scale(house.zone);ox,oy=City.origin(house.zone)
      wx=ox+house.x.to_f/scale;wy=oy+house.y.to_f/scale
      opening=@scene.door_opening(house)
      unit=house.h*@cell/scale;x=sx(wx);y=sy(wy);z=depth(wy)
      door_target(house,x,y,house.w*@cell/scale,unit,z) if house==@clickable_home
      structure(house.id,x,y,unit,z+7,0,opening) if opening>0
    end
    def room_floor
      w=@g.world;x,y=w.origin
      @cell=[@cell,(H-82)/20.7].min
      @vx=x;@vy=y;@anchor=0.602
      box(0,0,W,H,0x17202a,0)
      structure('inside-room-'+w.interior.to_s,sx(x),sy(y),2*@cell,2)
      w.furniture.each do |kind,dx,dy,_,span|
        @cover<<structure("inside-#{kind}",sx(x+dx),sy(y+dy),2*@cell,depth(y+dy+span/2))
      end
    end
    def furnished_room
      host=@g.field_cast.fetch(:resident)
      x,y=host.x,host.y
      if @g.house.resident=='花子'
        field_art(art_person(:delia),true,0,0,sx(x),sy(y),field_height(art_person(:delia),true,at:[x,y]),depth(y)+2)
      else
        cast=[[34,37,44],[37,56,130],[56,34,130],[130,44,37]][@g.world.style]
        citizen(x,y,cast[(@g.house.x+@g.house.y)%cast.size],0,0,:idle)
      end
      dx,dy,rise=@g.world.marker
      if @g.visits[@g.house.id].to_i<1
        mark(:spark,sx(dx),sy(dy)-@cell*rise+Math.sin(@clock*2)*3,19,19,GOLD,depth(dy)+5,210)
      end
    end
    def home_hud
      h=@g.house
      panel(25,22,488,98,INK,EDGE)
      label(48,54,h.title,27,WHITE,:left,UI+4,true)
      state=@g.visits[h.id]
      text=state.to_i==0 ? '调查'+@g.world.object_name+'，再向住户打听' : state==1 ? '物件已调查，去听住户的证词' : '住户记得你上次的选择'
      label(49,90,text,19, state ? AQUA : MUTE,:left,UI+4)
      target=@g.station
      box_prompt(:use,'F',@g.instruction(target)) if target
      label(W-34,H-39,'WASD  移动     F  互动     从南门回街上',17,WHITE,:right,UI+4)
    end
    def resident_words
      title,words=@g.room_text
      panel(108,535,1224,275,INK,EDGE,MENU+3,253,19)
      label(155,582,title,31,GOLD,:left,MENU+7,true)
      rows(words,39).each_with_index { |line,i| label(155,633+i*37,line,24,WHITE,:left,MENU+7) }
      if @g.room_choice
        choice([:preserve,true],666,741,305,51,'记入街区档案',@scene.index==0)
        choice([:preserve,false],982,741,300,51,'留给住户保管',@scene.index==1)
      else
        choice(:advance,1020,741,257,51,'回车   合上',true)
      end
    end
  end
end
