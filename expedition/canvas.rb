require_relative 'field_light'
require_relative 'field_mesh'
require_relative 'field_attention'
module Azure
  W,H = 1440,864
  # Map positions, mouse targets and UI use design coordinates. Sprites and
  # fonts are rasterized into the Mac framebuffer at its own pixel density.
  PIXELS=16.0/9
  DISPLAY_W,DISPLAY_H=(W*PIXELS).round,(H*PIXELS).round
  # One sprite pool, a bounded cache for labels and a small LRU for map
  # textures. Immutable UI art is rasterized once; animations move sprites.
  class Canvas
    INK=0x0e2633
    PANEL=0x142f3b
    EDGE=0x598187
    WHITE=0xfff9eb
    MUTE=0xc0d9d4
    GOLD=0xffdb83
    AQUA=0x78ecd2
    RED=0xff7059
    UI=70_000
    MENU=80_000
    GLYPHS=(%i[electric grass fire water normal dark psychic ice rock]+%i[disc glow ring field target spark arrow alarm lane arc streak gust petal
                            gem compass feather shade trainer pin heart shine]).each_with_index.to_h.merge(fairy:29)
    attr_reader :buttons

    def initialize
      @viewport=Viewport.new(0,0,DISPLAY_W,DISPLAY_H)
      @viewport.z=400_001
      @pool=[]; @buttons=[]
      @files={}; @chunks={}; @labels={}; @plates={}
      @areas={};@warnings={}
      prepare_illustrations
      prepare_field_meshes
      prepare_field_light
      @marks=file("Expedition/art/marks")
      @white=Bitmap.new(4,4)
      @white.fill_rect(0,0,4,4,Color.new(255,255,255))
      local=File.exist?('Fonts/RebornHan.ttf')
      @font=local ? 'Reborn Han' : 'Hiragino Sans GB'
      @em=local ? 1.536 : 1.0
    end
    def dispose
      @front_sheets&.each_value(&:dispose)
      @pool.each(&:dispose)
      [@files,@chunks,@labels,@plates,@areas,@warnings].each { |d| d.each_value(&:dispose) }
      @drawings.each_value { |b,_| b.dispose }
      @expressions.each_value { |entry| entry[0].dispose }
      @architecture.each_value { |e| e[0].dispose } if @architecture
      trim_field_meshes(true)
      @texture_pack.close
      @haze.dispose if @haze
      @cirrus.dispose if @cirrus
      @white.dispose
      @viewport.dispose
    end
    def file(name)
      @files[name] ||= Bitmap.new(name+'.png')
    end
    def chunk(i,j)
      name="#{@g.city? ? 'streets' : 'land'}/#{i}_#{j}"
      @chunks[name]=@chunks.delete(name) || Bitmap.new("Expedition/#{name}.png")
    end
    def draw(scene)
      @next=0; @art_frame+=1
      @scene=scene; @g=scene.game; @clock=scene.clock
      @buttons.clear
      @cover=[]
      @hit_depth={}.compare_by_identity
      if scene.mode==:title
        city_title
      elsif scene.mode==:shelf
        books
      elsif scene.mode==:threads
        threads
      elsif scene.mode==:readout
        first_testimony
      elsif scene.mode==:globe
        planet
      elsif scene.mode==:ecology
        ecology_book
      elsif scene.mode==:bag
        bag_panel
      elsif scene.mode==:ceremony
        evolution_film
      elsif scene.mode==:dialogue
        dialogue
      else
        landscape
        if scene.mode==:play
          @g.house ? home_hud : (scene.reel? ? story_hud : hud)
        else
          box(0,0,W,H,INK,MENU,scene.mode==:resident ? 67 : 208)
          case scene.mode
          when :journal,:log then journal
          when :map then @g.city? ? city_map : chart
          when :conch then shell
          when :party then team
          when :evolution then evolution_panel
          when :resident then resident_words
          when :pause then pause
          end
        end
      end
      if scene.error
        panel(250,85,940,56,INK,RED,MENU+300)
        label(W/2,113,scene.error,22,WHITE,:center,MENU+301)
      end
      (@next...@pool.size).each { |i| @pool[i].visible=false }
      @architecture.shift.last[0].dispose while @architecture && @architecture.size>48
      trim_field_meshes
      trim_illustrations
      @expressions.delete_if do |_,entry|
        next false if @art_frame-entry[3]<=12
        entry[0].dispose
        true
      end
      @chunks.shift.last.dispose while @chunks.size>28
      @areas.shift.last.dispose while @areas.size>5
      @warnings.shift.last.dispose while @warnings.size>16
      @labels.shift.last.dispose while @labels.size>410
      @plates.shift.last.dispose while @plates.size>160
    end
    def put(b,x,y,w,h,z,rect=nil,tint=nil,alpha=255,rot=0,add=false)
      return if alpha<=0 || w<=0 || h<=0
      s=@pool[@next] ||= Sprite.new(@viewport)
      @next+=1
      s.visible=true
      s.bitmap=b unless s.bitmap.equal?(b)
      if rect
        rx,ry,sw,sh=rect
      else
        rx=ry=0; sw=b.width; sh=b.height
      end
      s.src_rect.set(rx,ry,sw,sh)
      s.ox=sw/2; s.oy=sh/2
      s.zoom_x=w.to_f*PIXELS/sw; s.zoom_y=h.to_f*PIXELS/sh
      s.x=(x*PIXELS).round; s.y=(y*PIXELS).round; s.z=z.to_i
      s.mirror=false
      s.tone.set(0,0,0,0)
      s.angle=rot
      s.opacity=alpha.to_i.clamp(0,255)
      s.blend_type=add ? 1 : 0
      if tint
        s.color.set(tint>>16,(tint>>8)&255,tint&255,255)
      else
        s.color.alpha=0
      end
      s
    end
    def mark(kind,x,y,w,h,c,z,alpha=255,rot=0,add=false)
      n=GLYPHS.fetch(kind)
      put(@marks,x,y,w,h,z,[n%6*256,n/6*256,256,256],c,alpha,rot,add)
    end
    def box(x,y,w,h,c,z=UI,alpha=255)
      put(@white,x+w/2.0,y+h/2.0,w,h,z,nil,c,alpha)
    end
    def rgb(c)
      Color.new(c>>16,(c>>8)&255,c&255,255)
    end
    def rounded(b,x,y,w,h,r,c)
      q=rgb(c)
      b.fill_rect(x,y+r,w,h-r*2,q)
      r.times do |a|
        inset=(r-Math.sqrt(r*r-(r-a-0.5)**2)).round
        b.fill_rect(x+inset,y+a,w-inset*2,1,q)
        b.fill_rect(x+inset,y+h-1-a,w-inset*2,1,q)
      end
    end
    def panel(x,y,w,h,fill=PANEL,line=EDGE,z=UI,alpha=244,r=16)
      key=[w,h,r,fill,line]
      b=@plates.delete(key)
      unless b
        b=Bitmap.new(w,h)
        rounded(b,0,0,w,h,r,line)
        rounded(b,2,2,w-4,h-4,r-2,fill)
      end
      @plates[key]=b
      put(b,x+w/2,y+h/2,w,h,z,nil,nil,alpha)
    end
    def label(x,y,str,size,c=WHITE,align=:left,z=UI+8,bold=false,stroke=false,alpha=255)
      str=str.to_s
      return if str.empty?
      scale=[1.0/PIXELS,(size*@em)/95].max
      key=[str,size,c,bold,stroke]
      b=@labels.delete(key)
      unless b
        f=@white.font
        f.name=@font; f.size=(size*@em/scale).round; f.bold=false
        f.color=rgb(c)
        f.shadow=false if f.respond_to?(:shadow=)
        f.outline=stroke if f.respond_to?(:outline=)
        f.out_color=rgb(INK) if f.respond_to?(:out_color=)
        w,h=@white.text_size(str).width+12,(size*@em*1.5/scale+10).ceil
        b=Bitmap.new(w,h)
        b.font=f
        if stroke
          b.font.color=rgb(INK)
          [[-2,0],[2,0],[0,-2],[0,3]].each { |u,v| b.draw_text(5+u,v,w-6,h,str) }
          b.font.color=rgb(c)
        end
        # SDL_ttf synthetic bold closes small Han counters. Add only a
        # single pixel (two for the main title) of weight ourselves.
        weight=bold ? (size>56 ? 2 : 1) : 0
        (0..weight).each { |i| b.draw_text(5+i,0,w-6,h,str) }
      end
      @labels[key]=b
      dx=align==:center ? 0 : (align==:right ? -1 : 1)*(b.width/2-5)
      put(b,x+dx*scale,y,b.width*scale,b.height*scale,z,nil,nil,alpha)
    end
    def button(key,x,y,w,h,silhouette=nil,depth=nil)
      entry=[key,x,y,w,h,silhouette]
      @buttons<<entry
      @hit_depth[entry]=depth if depth
      mx,my=@scene.mouse
      mx>=x && mx<x+w && my>=y && my<y+h
    end
    def sprite_bounds(sprite)
      rect=sprite.src_rect
      left=(sprite.x-sprite.ox*sprite.zoom_x)/PIXELS
      top=(sprite.y-sprite.oy*sprite.zoom_y)/PIXELS
      [left,top,rect.width*sprite.zoom_x/PIXELS,rect.height*sprite.zoom_y/PIXELS]
    end
    def silhouette_button(key,sprite)
      button(key,*sprite_bounds(sprite),sprite,sprite.z)
    end
    def mon_button(key,sprite,x,y,w,h)
      # Large cels can have empty sky between their wings. A small companion
      # still gets a comfortable click target around its visible body.
      return silhouette_button(key,sprite) if [w,h].max>@cell*3.5
      hit_w=[48,w+18].max; hit_h=[48,h+22].max
      button(key,x+(w-hit_w)*0.5,y+(h-hit_h)*0.5,hit_w,hit_h,nil,sprite.z)
    end
    def covers_pixel?(sprite,mx,my)
      rect=sprite.src_rect
      u=((mx*PIXELS-sprite.x)/sprite.zoom_x+sprite.ox).floor
      v=((my*PIXELS-sprite.y)/sprite.zoom_y+sprite.oy).floor
      u.between?(0,rect.width-1) && v.between?(0,rect.height-1) &&
        sprite.bitmap.get_pixel(rect.x+u,rect.y+v).alpha>24
    end
    def click(mx,my)
      p=@buttons.reverse_each.find do |entry|
        _,x,y,w,h,sprite=entry;z=@hit_depth[entry]
        next false unless mx>=x && mx<x+w && my>=y && my<y+h
        next false if z && @cover.any? { |obj| obj.z>z && covers_pixel?(obj,mx,my) }
        !sprite || covers_pixel?(sprite,mx,my)
      end
      p && p.first
    end
    def tag(x,y,key,z=UI+7,back=WHITE,w=32)
      panel(x-w/2,y-15,w,30,back,back,z,255,8)
      label(x,y,key,18,INK,:center,z+1,true)
    end
    def bar(x,y,w,h,rate,c,z=UI+5)
      box(x,y,w,h,0x37515b,z)
      box(x,y,(w*rate.clamp(0.0,1.0)).round,h,c,z+1)
    end
    def world_point(x,y)
      [@vx+(x-W*0.5)/@cell,@vy+(y-H*@anchor)/@cell]
    end
    def sx(x); W*0.5+(x-@vx)*@cell; end
    def sy(y); H*@anchor+(y-@vy)*@cell; end
    def degrees(u,v); -Math.atan2(v,u)*180/Math::PI; end
  end
end
