# Pure map camera and hit projection. The Earth wraps in longitude.
module Azure
  module City
    class Compass
      attr_reader :scale,:x,:y,:port
      WIDTH=1440
      TOP=79
      HEIGHT=640
      MID=TOP+HEIGHT/2
      def initialize(key)
        @port=PORTS.fetch(key)
        @scale=1.0
        @x=@y=0.5
      end
      def earth?; port.layer==:earth; end
      def list; LAYERS[port.layer]; end
      def width; WIDTH*scale; end
      def height; HEIGHT*scale; end
      def offset(x)
        earth? ? (x+0.5)%1.0-0.5 : x
      end
      def project(u,v)
        [WIDTH/2+offset(u-x)*width,MID+(v-y)*height]
      end
      def center(x,y)
        edge=0.5/scale
        @x=earth? ? x%1.0 : x.clamp(edge,1.0-edge)
        @y=y.clamp(edge,1.0-edge)
      end
      def select(key,follow=true)
        p=PORTS.fetch(key)
        return unless p.layer==port.layer
        @port=p
        center(*port.uv) if follow && scale>1
      end
      def zoom(value,point=nil)
        before=scale
        @scale=value.clamp(1.0,5.0)
        if scale==1
          center(0.5,0.5)
        elsif point
          v=1.0/before-1.0/scale
          center(x+v*(point[0]-WIDTH/2)/WIDTH,y+v*(point[1]-MID)/HEIGHT)
        else
          center(*port.uv)
        end
      end
      def drag(dx,dy)
        center(x-dx/width,y-dy/height)
      end
      def direction(dx,dy)
        u,v=port.uv
        dest=list.reject { |k| k==port }.min_by do |k|
          a,b=k.uv
          l=offset(a-u)*WIDTH;m=(b-v)*HEIGHT
          dot=l*dx+m*dy
          dot<=0 ? Float::INFINITY : Math.hypot(l,m)+2.5*(l*dy-m*dx).abs
        end
        a,b=dest.uv
        select(dest.key) if offset(a-u)*WIDTH*dx+(b-v)*HEIGHT*dy>0
      end
    end
  end

  class Scene
    attr_reader :compass,:shade_token
    def open_world(key=nil)
      key ||= game.local_port
      key=:homeport if key==:reborn && !game.done?(:greet) && game.done?(:crash)
      @compass=City::Compass.new(key)
      @shade_token=compass.list.map { |port| [port,game.visibility(port)] }
      @drag=nil
      menu(:globe)
    end
    def globe_input(dt,back,enter)
      m=compass
      return resume if back || tap(:M)
      return open_atlas(true) if tap(:X)
      return open_atlas(false) if tap(:B) || @click==:basin
      if tap(:T) || @click==:flip_layer
        return open_world(m.earth? ? :origin : (game.abroad? ? :homeport : :reborn))
      end
      if tap(:R) || @click==:home_marker
        open_world(game.local_port)
        @compass.select(game.local_port)
        return
      end
      if tap(:F) || @click==:cross
        return resume if game.sail(m.port.key)
      end
      if tap(:TAB) || @click==:detail
        return open_atlas(false) if m.port.key==:reborn
        if m.port.scene && game.visibility(m.port)==:visited
          open_atlas(true)
          @index=m.port.scene
          return
        end
      end
      ax=edge(:LEFT,:RIGHT);ay=edge(:UP,:DOWN)
      m.direction(ax,ay) if ax!=0 || ay!=0
      if @click.is_a?(Array) && @click[0]==:point
        m.select(@click.last,false)
      elsif @click==:surface
        @drag=mouse
      elsif @click==:zoom_in
        m.zoom(m.scale*1.62)
      elsif @click==:zoom_out
        m.zoom(m.scale/1.62)
      end
      m.zoom(m.scale<1.5 ? 2.4 : (m.scale<4.9 ? 5 : 1)) if enter || tap(:Z)
      if mouse[0]>=0 && Input.press?(Input::MOUSELEFT) && @drag
        m.drag(mouse[0]-@drag[0],mouse[1]-@drag[1])
        @drag=mouse
      else
        @drag=nil
      end
      wheel=Input.scroll_v
      if mouse[0]>=0 && mouse[1].between?(City::Compass::TOP,710) && wheel!=0
        m.zoom(m.scale*(1.2**wheel.clamp(-2,2)),mouse)
      end
      m.drag(-axis(:A,:D)*dt*700,-axis(:W,:S)*dt*700)
    end
  end
end
