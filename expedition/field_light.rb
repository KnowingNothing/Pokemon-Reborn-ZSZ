module Azure
  # Low-frequency colour from the district painting or stitched island tiles.
  # Coordinates refer to the centre of a lightmap pixel, including at map edges.
  class GroundLight
    def initialize(data)
      @maps={}
      data.each do |key,(width,height,encoded)|
        rgb=encoded.unpack1('m0')
        raise "Invalid ground light for #{key}" unless width>0 && height>0 && rgb.bytesize==width*height*3
        @maps[key]=[width,height,rgb]
      end
    end

    def sample(key,u,v)
      w,h,rgb=@maps.fetch(key)
      x=(u*w-0.5).clamp(0.0,w-1.0); y=(v*h-0.5).clamp(0.0,h-1.0)
      ix=x.floor; iy=y.floor; tx=x-ix; ty=y-iy
      a=(iy*w+ix)*3; b=ix+1<w ? a+3 : a
      c=iy+1<h ? a+w*3 : a; d=c+b-a
      3.times.map do |i|
        near=rgb.getbyte(a+i)*(1-tx)+rgb.getbyte(b+i)*tx
        far=rgb.getbyte(c+i)*(1-tx)+rgb.getbyte(d+i)*tx
        near+(far-near)*ty
      end
    end
  end

  class Canvas
    # Screen-space direction of a floor shadow, density, ambient RGB, and
    # reflectivity. An actor keeps its ink while adapting to the local light.
    FieldSun=Struct.new(:dx,:dy,:density,:ambient,:gloss,:key,:key_strength)
    SUN={
      meadow: FieldSun.new(0.45,0.26,81,[3,3,-2],0,0xffedba,0.40),
      stone:  FieldSun.new(0.52,0.26,92,[5,2,-2],0,0xffdfac,0.44),
      coast:  FieldSun.new(0.38,0.22,75,[0,3,7],0,0xdaf2ff,0.37),
      woods:  FieldSun.new(0.26,0.18,64,[-6,0,-5],0,0xd8f1bb,0.32),
      hall:   FieldSun.new(-0.27,0.18,66,[-5,-2,3],0,0xecdaff,0.27),
      rain:   FieldSun.new(0.22,0.16,60,[-7,-4,3],0.15,0xcce5ff,0.24),
      shrine: FieldSun.new(-0.43,0.24,79,[4,0,5],0.27,0xffdfae,0.54)
    }.freeze

    def field_sun(zone)
      unless @g.city?
        return SUN.fetch([:meadow,:woods,:stone,:coast,:stone,:coast].fetch(zone))
      end
      return SUN[:shrine] if [15,18].include?(zone)
      return SUN[:hall] if [8,11,12,13,14].include?(zone)
      return SUN[:rain] if [0,2,7].include?(zone) && !@g.morning?
      return SUN[:woods] if [3,9,21,25].include?(zone)
      return SUN[:coast] if [4,6,10,16,17,22].include?(zone)
      SUN[:stone]
    end

    def prepare_field_light
      @floor_light=GroundLight.new(JSON.parse(File.binread('Expedition/ground-light.json')))
    end

    def set_field_light
      z=@g.zone
      @sun=field_sun(z)
      @on_ground=true
      if @g.city?
        @map_key=z.to_s
        @floor_x,@floor_y=City.origin(z); @floor_w,@floor_h=City.size(z)
      else
        @map_key='island'
        @floor_x=@floor_y=-0.5; @floor_w=@g.world.width; @floor_h=@g.world.height
      end
    end

    def foot_light(x,y)
      wx,wy=world_point(x,y)
      rgb=@floor_light.sample(@map_key,(wx-@floor_x)/@floor_w,(wy-@floor_y)/@floor_h)
      luma=rgb[0]*0.24+rgb[1]*0.62+rgb[2]*0.14
      exposure=((luma-120)*0.13).clamp(-15,11)
      tone=3.times.map { |i| @sun.ambient[i]+exposure+((rgb[i]-luma)*0.17).clamp(-16,16) }
      @g.ground.each do |patch|
        radius=patch[:rad]+0.8; dx=wx-patch[:x]; dy=wy-patch[:y]
        next if dx.abs>=radius || dy.abs>=radius
        weight=(1-Math.sqrt(dx*dx+dy*dy)/radius)*((patch[:until]-@now)*1.4).clamp(0.0,1.0)
        next unless weight>0
        colour=TYPES.fetch(patch[:type])[1]
        3.times do |i|
          channel=(colour>>(16-8*i))&255
          tone[i]+=(channel-70)*0.14*weight
          rgb[i]+=(channel-rgb[i])*0.58*weight
        end
      end
      tint=(rgb[0].to_i<<16)|(rgb[1].to_i<<8)|rgb[2].to_i
      [tone,tint,luma]
    end

    # A continuous affine projection of the current cel, registered at its
    # actual sole. Short/long and left/right masks preserve asymmetric poses.
    def floor_projection(path,original,dir,frame,count,rows,mirror,mid,foot,height,x,y,scale,lift,luma,alpha)
      mask=art_file('shadow/'+path)
      w,h=mask.width/count,mask.height/(rows*4)
      long=@sun.dx.abs>=0.35
      reverse=(@sun.dx<0) != mirror
      variant=(long ? 2 : 0)+(reverse ? 1 : 0)
      slope=long ? 0.52 : 0.27
      reach=1+(luma-120)*0.0012
      flat=(@sun.dx.abs*reach/slope).clamp(0.77,1.04)
      dx=slope*flat*(@sun.dx<0 ? -1 : 1); dy=@sun.dy*reach
      offset=(foot-original['h']*0.5)*scale+lift
      cx=x+(original['w']*0.5-mid)*scale*flat+dx*offset
      cy=y+dy*offset
      density=@sun.density*alpha/255.0
      gap=(lift/height).clamp(0.0,0.65)
      mark(:glow,x,y+height*0.014,height*(0.48+gap*0.4),height*0.14,0x202c35,753,density*(1.22-gap))
      mark(:disc,x,y+height*0.006,height*0.28,height*0.064,0x172532,754,density*(0.67-gap))
      s=put(mask,cx,cy,w*2*scale*flat,h/0.32*scale*dy,755,
            [frame*w,(dir+variant*rows)*h,w,h],0x293444,density*(1-gap*0.55))
      s.mirror=mirror
    end

    def floor_reflection(bitmap,region,mirror,cx,foot,y,xscale,yscale,lift,alpha)
      return unless @sun.gloss>0 && lift<14
      rx,ry,w,h=region
      bottom=foot.round.clamp(1,h); band=[2,(h*0.095).round].max
      4.times do |i|
        finish=bottom-i*band; break if finish<=0
        n=[band,finish].min; row=finish-n
        s=put(bitmap,cx,y+(foot-row-n*0.5)*yscale*0.59+lift*0.42,
              w*xscale,n*yscale*0.59,749,[rx,ry+row,w,n],nil,alpha*@sun.gloss*(1-i/4.0)*(1-lift/18.0))
        s.mirror=mirror; s.zoom_y=-s.zoom_y
        s.tone.set(-9,-6,5,35)
      end
    end
  end
end
