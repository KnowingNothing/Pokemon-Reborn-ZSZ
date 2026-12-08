# Validate the shipped resources with the same Metal bundle used by mkxp.
require 'json'
expedition=File.expand_path(ARGV.fetch(0))
require File.join(expedition,'field_mesh.bundle')
AzureFieldMesh.start(File.binread(File.join(expedition,'field_mesh.metal')))
gallery=File.join(expedition,'gallery')
catalog=JSON.parse(File.binread(File.join(gallery,'index.json')))
models=File.join(gallery,'models')
tested=0
subjects=catalog['mon'].keys+catalog['people'].keys.map { |id| "trainer-#{id}" }
subjects.each do |id|
  human=id.start_with?('trainer-')
  layout=human ? 'trainer_clips.json' : 'mesh_clips.json'
  clips=JSON.parse(File.binread(File.join(expedition,layout)))
  offset=0
  clips.each_with_index do |(name,n),i|
    at=offset+n/2-1
    lens=[(i+1)*0.63,human ? 0.18 : 0.42,0.04,74,0.40,0.22,0,0,human ? 1 : 0]
    lens.concat([0.16,-0.06,0.56,0.3,0.1,0.2]) if human
    raw,w,h,_,_,_,bw,bh,_,_,sw,sh=AzureFieldMesh.draw(File.join(models,id),[2,at,0.5,at+1,0.5],lens)
    raise "Bad bounds #{id}/#{name}" unless raw.bytesize==w*h*4 && [bw,sw].max<=w && bh+2+sh<=h
    has_pixels=(0...bh).step(2).any? do |y|
      (0...bw).step(2).count { |x| raw.getbyte((y*w+x)*4+3)>96 }>=3
    end
    raise "Empty mesh #{id}/#{name}" unless has_pixels
    tested+=1; offset+=n
  end
end
%w[pikachu arceus trainer-ash trainer-misty].each do |id|
  human=id.start_with?('trainer-')
  views=[0.31,0.34,0.37,0.40,0.43].map do |yaw|
    args=[yaw,0.26,0,160,0.4,0.22,0,0,human ? 1 : 0]
    args.concat([0,0,0.56,0,0,0]) if human
    AzureFieldMesh.draw(File.join(models,id),[1,0,1.0],args).first
  end
  raise "Repeated small-angle views for #{id}" unless views.uniq.size==views.size
end
puts "#{subjects.size} models, #{tested} actions, continuous turn samples passed"

# Compare frozen body poses in floor coordinates. The transparent tile grows
# as a jet develops, so byte offsets inside two raw bitmaps cannot be compared.
def flame_sample(models,id,yaw,time,joy,alarm,effort)
  raw,w,_,res,l,t,bw,bh=AzureFieldMesh.draw(File.join(models,id),[1,0,1.0],
    [yaw,0.42,0.0,194,0.38,0.22,0,0,0,time,0,joy,alarm,effort,0,0,0,0.7,1])
  [raw,w,l,t,bw,bh,res]
end

def at_floor(frame,x,y)
  raw,w,l,t,bw,bh=frame
  x-=l;y-=t
  x>=0 && y>=0 && x<bw && y<bh ? raw.byteslice((y*w+x)*4,4).bytes : [0,0,0,0]
end

%w[cyndaquil quilava typhlosion charmeleon charizard ponyta moltres].each do |name|
  calm=flame_sample(models,name,2.35,0.3,0,0,0)
  later=flame_sample(models,name,2.35,1.1,0,0,0)
  vent=%w[cyndaquil quilava typhlosion].include?(name)
  raise "Wrong resting fire #{name}" unless (calm==later)==vent
  # Distinct pulse states at the same instant, including Cyndaquil's short
  # greeting and its full strength command.
  awake=[[1,0,0],[0,1,0],[0,0,1]].map { |m| flame_sample(models,name,2.35,0.3,*m) }
  raise "Unresponsive fire #{name}" unless awake.uniq.size==3 && awake.none? { |f| f==calm }
end

require 'zlib'
base=File.join(models,'cyndaquil')
data=Zlib.inflate(File.binread(base+'.mesh').byteslice(4..-1))
_,vertices,indices,_,mats=data.unpack('L<5')
start=20+vertices*16+indices*4+mats*32
ports=File.binread(base+'.ports').byteslice(12..-1)
found=Array.new(4,false)
8.times do |angle|
  yaw=angle*Math::PI/4
  calm=flame_sample(models,'cyndaquil',yaw,1.4,0,0,0)
  live=flame_sample(models,'cyndaquil',yaw,1.4,0,0,1)
  4.times do |i|
    record=ports.byteslice(i*44,44)
    ids=record.unpack('L<3');w=record.byteslice(12,12).unpack('e3')
    tri=ids.map { |id| data.byteslice(start+id*8,6).unpack('s<3').map { |q| q/2048.0 } }
    a,b,c=tri
    root=3.times.map { |k| a[k]*w[0]+b[k]*w[1]+c[k]*w[2] }
    u=b.zip(a).map { |n,m| n-m };v=c.zip(a).map { |n,m| n-m }
    normal=[u[1]*v[2]-u[2]*v[1],u[2]*v[0]-u[0]*v[2],u[0]*v[1]-u[1]*v[0]]
    norm=Math.sqrt(normal.sum { |k| k*k }); length=record.byteslice(40,4).unpack1('e')
    x,y,z=3.times.map { |k| root[k]+0.30*length*normal[k]/norm }
    screen_x=((x*Math.cos(yaw)+z*Math.sin(yaw))*live[6]).round
    screen_y=(((-x*Math.sin(yaw)+z*Math.cos(yaw))*Math.sin(0.42)-y*Math.cos(0.42))*live[6]).round
    lit=(-4..4).any? do |dx|
      (-4..4).any? do |dy|
        hot=at_floor(live,screen_x+dx,screen_y+dy);old=at_floor(calm,screen_x+dx,screen_y+dy)
        hot[3]>90 && hot[0]>195 && hot[1]>74 && hot[0]>hot[2]+65 &&
          (old[3]<45 || (hot[1]-old[1]).abs>36)
      end
    end
    found[i]||=lit
  end
end
raise "Missing outward fire along skin normals: #{found.inspect}" unless found.all?
puts '7 fire rigs respond to context; all four back vents emit along their own moving skin normals'
