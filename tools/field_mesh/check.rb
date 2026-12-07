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
