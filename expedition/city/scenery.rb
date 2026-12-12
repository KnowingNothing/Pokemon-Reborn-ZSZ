module Azure
  module City
    # Coordinates are measured on the 720 x 480 district paintings. The sole
    # polygon blocks movement; the drawn silhouette can extend far above it.
    module Scenery
      def self.ellipse(x,y,rx,ry)
        20.times.map do |i|
          a=i*Math::PI/10
          [x+rx*Math.cos(a),y+ry*Math.sin(a)]
        end
      end

      def self.rect(x,y,w,h)
        [[x-w,y-h],[x+w,y-h],[x+w,y+h],[x-w,y+h]]
      end

      def self.prop(kind,v)
        x,y,w,h=v
        case kind
        when 'lamp'
          base=ellipse(x,y,w*0.13,1.35)
          lights=[[-0.36,0.20],[0,0.10],[0.36,0.20]].map { |u,t| ellipse(x+w*u,y-h*(1-t),w*0.12,h*0.10) }
          ink=[rect(x,y-h*0.43,[w*0.075,0.78].max,h*0.40),ellipse(x,y-1.5,w*0.16,2.1),
               [[x-w*0.39,y-h*0.76],[x,y-h*0.62],[x+w*0.39,y-h*0.76],[x,y-h*0.68]]]+lights
        when 'post'
          base=ellipse(x,y,w*0.38,[1.8,w*0.23].min)
          ink=[rect(x,y-h*0.38,w*0.14,h*0.36),ellipse(x,y-h*0.81,w*0.48,h*0.14),
               [[x-w*0.46,y-h*0.86],[x,y-h],[x+w*0.46,y-h*0.86]],ellipse(x,y-1,w*0.36,1.8)]
        when 'column'
          base=ellipse(x,y-2,w*0.50,[w*0.29,5.5].min)
          ink=[rect(x,y-h*0.49,w*0.36,h*0.47),ellipse(x,y-h*0.91,w*0.50,h*0.09),ellipse(x,y-4,w*0.50,5),base]
        when 'ridge','crystal'
          base=ellipse(x,y-1.8,w*(kind=='ridge' ? 0.40 : 0.29),[4.5,h*0.21].min)
          ink=[ellipse(x,y-h*0.5,w*0.48,h*0.5)]
        when 'tree'
          base=ellipse(x,y-1,w*0.13,[w*0.10,4].min)
          ink=[rect(x,y-h*0.25,w*0.062,h*0.23),ellipse(x,y-h*0.67,w*0.45,h*0.31),
               ellipse(x-w*0.23,y-h*0.56,w*0.26,h*0.20),ellipse(x+w*0.24,y-h*0.58,w*0.25,h*0.22)]
        when 'basin'
          base=ellipse(x,y,w*0.50,h*0.50)
          ink=[base,ellipse(x,y-h*0.24,w*0.47,h*0.52)]
        when 'bench','rail'
          x,y,u,b,height=v;dx=u-x;dy=b-y;len=Math.hypot(dx,dy)
          nx=-dy/len;ny=dx/len;thick=kind=='rail' ? 1.1 : 2.3
          base=[[x-nx*thick,y-ny*thick],[u-nx*thick,b-ny*thick],[u+nx*thick,b+ny*thick],[x+nx*thick,y+ny*thick]]
          bars=kind=='rail' ? [[0.80,0.98],[0.47,0.58]] : [[0.50,0.68],[0.74,0.99],[0.30,0.45]]
          ink=bars.map { |lo,hi| [[x,y-height*lo],[u,b-height*lo],[u,b-height*hi],[x,y-height*hi]] }
          n=kind=='rail' ? [(len/7).round,1].max : 1
          (0..n).each do |i|
            f=i.to_f/n;px=x+dx*f;py=y+dy*f
            ink<<rect(px,py-height*0.51,kind=='rail' ? 0.73 : 1.1,height*0.51)
          end
        else
          raise "Unknown scenery: #{kind}"
        end
        [base,ink]
      end

      # Each knot follows the painted rope. A positive width denotes an
      # upright; intermediate zero-width knots describe the sag of the span.
      def self.rope(knots)
        top=knots.map { |x,y,_,_| [x,y-0.5] }
        bottom=knots.reverse.map { |x,y,_,_| [x,y+0.7] }
        foot=knots.map { |x,_,y,_| [x,y-1.0] }+knots.reverse.map { |x,_,y,_| [x,y+1.0] }
        ink=[top+bottom]
        knots.each do |x,y,base,width|
          next unless width>0
          ink<<rect(x,(y+base)*0.5,width*0.44,(base-y)*0.5)
          ink<<ellipse(x,y-0.5,width*0.55,[width*0.4,2.2].min)
        end
        [foot,ink]
      end

      # The shell's floor projection and the facade's depth use the same
      # sill and foreshortened side walls as the hinged door mesh.
      def self.house(h)
        x,y,w,height=h.x,h.y,h.w,h.h
        d=[0.35*height,0.28*w].min*Math.sin(0.59)
        foot=[[x-w*0.46,y-d],[x+w*0.46,y-d],[x+w*0.46,y-1],[x-w*0.46,y-1]]
        roof=[[0.01,0.52],[0.08,0.43],[0.12,0.41],[0.14,0.31],[0.32,0.29],[0.44,0.12],
              [0.51,0.04],[0.60,0.16],[0.77,0.17],[0.89,0.32],[0.98,0.45],[0.95,0.58],
              [0.95,0.94],[0.88,1],[0.10,1],[0.045,0.94],[0.045,0.59]]
        outline=roof.map { |a,b| [x+(a-0.5)*w,y+(b-1)*height] }
        [foot,[outline]]
      end

      def self.read
        out=Hash.new { |hash,z| hash[z]=[] }
        STREETS.each do |z,list|
          list.each do |h|
            foot,ink=house(h)
            half,tall=City.door_size(h.w,h.h)
            building={'foot'=>foot,'ink'=>ink,'base'=>h.y,'home'=>h.id,
                      'door'=>[h.x-half,h.y-tall,h.x+half,h.y]}
            building['bounds']=[h.x,h.y,h.w,h.h,h.kind] if TILE_ZONES.include?(z)
            out[z]<<building
          end
        end
        File.foreach(File.join(__dir__,'architecture.txt')) do |line|
          next if line.start_with?('#') || line.strip.empty?
          zone,base,*points=line.split
          shape=points.map { |p| p.split(',').map(&:to_f) }
          out[zone.to_i]<<{'ink'=>[shape],'base'=>base.to_f}
        end
        File.foreach(File.join(__dir__,'scenery.txt')) do |line|
          next if line.start_with?('#') || line.strip.empty?
          zone,kind,*values=line.split
          if kind=='trace'
            polygons=values.join(' ').split('|').map do |part|
              part.split.map { |point| point.split(',').map(&:to_f) }
            end
            foot,*ink=polygons
          elsif kind=='rope'
            foot,ink=rope(values.map { |knot| knot.split(',').map(&:to_f) })
          else
            foot,ink=prop(kind,values.map(&:to_f))
          end
          piece={'foot'=>foot,'ink'=>ink,'kind'=>kind}
          if TILE_ZONES.include?(zone.to_i)
            piece['anchors']=values.flat_map { |p| p.split(',').map(&:to_f) }
          end
          out[zone.to_i]<<piece
        end
        out
      end
    end
  end
end
