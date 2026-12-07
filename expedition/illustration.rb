module Azure
  class Canvas
    LIBRARY='Expedition/gallery/'
    def prepare_illustrations
      @collection=JSON.parse(File.binread(LIBRARY+'index.json'))
      @drawings={}; @art_frame=0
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
      v=@drawings.delete(path)
      @drawings[path]=[v ? v[0] : Bitmap.new(LIBRARY+path+'.png'),@art_frame]
      @drawings[path][0]
    end
    def trim_illustrations
      while @drawings.size>36 && @drawings.first[1][1]!=@art_frame
        @drawings.shift[1][0].dispose
      end
    end
    def fitted(b,x,y,maxw,maxh,z,tint=nil)
      scale=[maxw.to_f/b.width,maxh.to_f/b.height].min
      put(b,x,y,b.width*scale,b.height*scale,z,nil,tint)
    end
    def photo_person(who)
      b=art_file('people/'+art_person(who)+'-face')
      fitted(b,219,682,286,237,MENU+6)
    end
    def art_height(name)
      return 53.0 unless name.start_with?('pkmn_')
      dm=@collection['mon'].fetch(name.delete_prefix('pkmn_'))['dm']
      (24+14*Math.sqrt(dm/3.0)).clamp(35,87)
    end
    def field_art(id,human,dir,frame,x,y,height,z,alpha=255)
      kind=human ? 'people' : 'mon'
      entry=@collection[kind].fetch(id)
      folder=kind
      direction=human ? [0,1,1,2].fetch(dir) : dir
      b=art_file(folder+'/'+id)
      w,h=entry.values_at('w','h')
      l,t,r,s=human ? [0,0,w,h] : entry['rect'][direction]
      region=[(frame%4)*w+l,direction*h+t,r,s]
      scale=[height/s.to_f,height*(human ? 1.0 : 1.50)/r].min
      wide=r*scale; tall=s*scale
      mirror=human && dir==2
      if @g.contours
        outline=put(b,x+0.85,y-tall*0.5+1.18,wide,tall,z-1,region,0x122435,alpha*0.69)
        outline.mirror=mirror
      end
      sprite=put(b,x,y-tall*0.5,wide,tall,z,region,nil,alpha)
      sprite.mirror=mirror
      sprite
    end
    def person(who,x,y,h,z,dir=0,frame=0)
      h*=0.72 if who==:boy
      h*=0.83 if [:molly,:max,:sam].include?(who)
      field_art(art_person(who),true,dir,frame,x,y,h,z)
    end
    def mon_art(id,x,y,h,z)
      id=id==:copy ? 'meowth' : id.to_s
      fitted(art_file('plates/'+id),x,y,h*1.28,h,z)
    end
    def walker(name,dir,frame,x,y,scale,z,alpha=255)
      if name.start_with?('pkmn_')
        id=name.delete_prefix('pkmn_')
        field_art(id,false,dir,frame,x,y,art_height(name)*scale,z,alpha)
      else
        id=name.start_with?('trchar') ? @resident.fetch(name[6..-1].to_i) : name.delete_suffix('_walk')
        field_art(id,true,dir,frame,x,y,art_height(name)*scale,z,alpha)
      end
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
