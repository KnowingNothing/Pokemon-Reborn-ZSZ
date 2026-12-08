# Generate small handbook portraits through the same Metal renderer as the field.
require 'json'
require 'zlib'
exp=File.expand_path(ARGV.fetch(0))
require File.join(exp,'field_mesh.bundle')
AzureFieldMesh.start(File.binread(File.join(exp,'field_mesh.metal')))
gallery=File.join(exp,'gallery')
index_path=File.join(gallery,'index.json')
index=JSON.parse(File.binread(index_path))
forms=JSON.parse(File.read(File.join(__dir__,'forms.json')))
def chunk(id,data)
  [data.bytesize].pack('N')+id+data+[Zlib.crc32(id+data)].pack('N')
end
forms.each do |id,info|
  base=File.join(gallery,'models',id)
  extents=JSON.parse(File.read(base+'.json')).fetch('extents')
  rise=info.fetch('height')/10.0
  idle,all=extents.values_at('idle','all').map { |pair| pair.map { |v| v*rise } }
  index['mon'][id]={'rise'=>rise,'reach'=>all.max,'standing'=>idle,'envelope'=>all}
end
# The party list uses a calm portrait of each fire-bearing body, even for
# original gallery members whose imported artwork depicts a battle posture.
fire=Dir[File.join(gallery,'models','*.ports')].map { |p| File.basename(p,'.ports') }
(forms.keys+fire).uniq.each do |id|
  base=File.join(gallery,'models',id)
  raw,w,_,_,_,_,bw,bh=AzureFieldMesh.draw(base,[1,0,1.0],[0.40,0.29,0.0,152,0.5,0.24,0,0,0,1.7])
  rows=bh.times.map { |y| "\0"+raw.byteslice(y*w*4,bw*4) }.join
  png="\x89PNG\r\n\x1a\n".b+chunk('IHDR',[bw,bh,8,6,0,0,0].pack('NNCCCCC'))+chunk('IDAT',Zlib.deflate(rows))+chunk('IEND','')
  File.binwrite(File.join(gallery,'icons',id+'.png'),png)
end
File.write(index_path,JSON.generate(index))
