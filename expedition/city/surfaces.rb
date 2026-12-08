require 'base64'
require 'zlib'

module Azure
  module City
    # The soles lie in the ground plane. These radii refer to the original
    # 720 x 480 painting and stay constant through camera zoom and room scale.
    class Surface
      WIDTH=720
      HEIGHT=480
      def initialize
        @rows=Array.new(HEIGHT) { "\0"*WIDTH }
      end
      def span(y,left,right,value)
        l=[left.ceil,0].max; r=[right.floor,WIDTH-1].min
        @rows[y][l,r-l+1]=value*(r-l+1) if r>=l
      end
      def polygon(points,value)
        edges=points.zip(points.rotate)
        lo,hi=points.map(&:last).minmax
        (lo.floor.clamp(0,HEIGHT-1)..hi.ceil.clamp(0,HEIGHT-1)).each do |v|
          cuts=[]
          edges.each do |(x,y),(u,w)|
            cuts<<x+(v-y)*(u-x).to_f/(w-y) if (y>v)!=(w>v)
          end
          cuts.sort.each_slice(2) { |l,r| span(v,l,r,value) }
        end
      end
      def lane(points,r)
        points.each_cons(2) do |(x,y),(u,v)|
          d=Math.hypot(u-x,v-y); next if d==0
          nx=(v-y)*r/d; ny=(x-u)*r/d
          polygon([[x+nx,y+ny],[u+nx,v+ny],[u-nx,v-ny],[x-nx,y-ny]],"\1")
        end
        points.each do |x,y|
          ((y-r).ceil.clamp(0,HEIGHT-1)..(y+r).floor.clamp(0,HEIGHT-1)).each do |v|
            dx=Math.sqrt([0,r*r-(v-y)**2].max)
            span(v,x-dx,x+dx,"\1")
          end
        end
      end
      def pack
        Base64.strict_encode64(Zlib::Deflate.deflate(@rows.join,8))
      end
      def self.foot?(mask,u,v)
        x=u.round; y=v.round
        return false if x<2 || y<1 || x>=WIDTH-2 || y>=HEIGHT-1
        i=y*WIDTH+x
        mask.getbyte(i)==1 && mask.getbyte(i-2)==1 && mask.getbyte(i+2)==1 &&
          mask.getbyte(i-WIDTH)==1 && mask.getbyte(i+WIDTH)==1
      end
    end
  end
end
