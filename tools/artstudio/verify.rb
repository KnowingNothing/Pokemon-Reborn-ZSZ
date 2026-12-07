# Compare the shipped cast against the playable scripts, including saved avatars.
require 'json'
base=File.expand_path('../../expedition',__dir__)
%w[catalog world sim journey battle city/topology city/chapters city/run city/contests].each { |n| require File.join(base,n) }
gallery=ARGV.fetch(0)
art=JSON.parse(File.read(File.join(gallery,'index.json')))
soles=JSON.parse(File.read(File.join(gallery,'soles.json')))
species=(Azure::City::Stories::MON.keys+Azure::City::FOES.keys.map(&:to_s)+%w[grimer tangrowth_pulse]).uniq
raise 'Species coverage differs from the campaign' unless species.sort==art['mon'].keys.sort
screen=Azure::City::Stories::ALL.values.flat_map { |reel| reel.cues.map(&:role) }.map(&:to_s).uniq
residents=Azure::City::CAST.select { |_,(_,walker,_)| walker }.keys.map(&:to_s)-%w[zero eve lumi]
people=(Azure::AVATARS+residents+%w[zel dad dockhand student passenger hiker young_ash]+screen-%w[lin]).uniq
people.each { |k| art['people'].fetch(k) unless art['mon'].key?(k) }
def size(path)
  data=File.binread(path,24)
  raise path unless data.start_with?("\x89PNG\r\n\x1a\n".b)
  data.byteslice(16,8).unpack('N2')
end
human=%i[idle walk run greet toss mend dodge hurt command]
mon=%i[idle walk run strike beam burst hurt greet dodge]
[[art['people'],'people',3,human],[art['mon'],'mon',4,mon]].each do |items,group,rows,actions|
  items.each do |key,entry|
    actions.each do |clip|
      name=key+(clip==:idle ? '' : '-'+clip.to_s)
      png=File.join(gallery,group,name+'.png')
      lighting=File.join(gallery,'light',group,name+'.png')
      raise "Bad directional masks #{lighting}" unless size(lighting)==[entry['w']*Azure::Motion::COUNTS.fetch(clip),entry['h']*rows/2]
      count=Azure::Motion::COUNTS.fetch(clip)
      sw=(entry['w']*0.5+entry['h']*0.27).ceil+4; sh=(entry['h']*0.32).ceil+4
      shadow=File.join(gallery,'shadow',group,name+'.png')
      raise "Bad floor projection #{shadow}" unless size(shadow)==[sw*count,sh*rows*4]
      anchors=soles.fetch(group).fetch(key).fetch(clip.to_s)
      raise "Bad foot position #{name}" unless anchors.size==rows*count && anchors.all? { |v| v.between?(1,entry['h']) }
      raise "Bad animation grid #{png}" unless size(png)==[entry['w']*Azure::Motion::COUNTS.fetch(clip),entry['h']*rows]
    end
    size(File.join(gallery,group,key+'-face.png'))
  end
end
%w[ash misty brock dawn serena].each { |who| raise who unless art['people'][who]['cel'] }
art['mon'].each do |k,v|
  %w[icons plates].each { |role| size(File.join(gallery,"#{role}/#{k}.png")) }
  raise k unless v['rect'].size==4 && v['rect'].all? { |x,y,w,h| w>0 && h>0 && x+w<=v['w'] && y+h<=v['h'] }
end
puts "Verified animation sheets for #{art['people'].size} characters and #{species.size} Pokémon forms."
