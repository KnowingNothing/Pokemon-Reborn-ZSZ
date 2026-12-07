# Compare the shipped cast against the playable scripts, including saved avatars.
require 'json'
base=File.expand_path('../../expedition',__dir__)
%w[catalog world sim journey battle city/topology city/chapters city/run city/contests].each { |n| require File.join(base,n) }
gallery=ARGV.fetch(0)
art=JSON.parse(File.read(File.join(gallery,'index.json')))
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
art['people'].each do |k,v|
  raise k unless size(File.join(gallery,"people/#{k}.png"))==[v['w']*4,v['h']*3]
  size(File.join(gallery,"people/#{k}-face.png"))
end
%w[ash misty brock dawn serena].each do |who|
  raise "Missing animation cel for #{who}" unless art['people'][who]['cel']
end
art['mon'].each do |k,v|
  raise k unless size(File.join(gallery,"mon/#{k}.png"))==[v['w']*4,v['h']*4]
  %w[icons plates].each { |role| size(File.join(gallery,role,"#{k}.png")) }
  raise k unless v['rect'].size==4 && v['rect'].all? { |x,y,w,h| w>0 && h>0 && x+w<=v['w'] && y+h<=v['h'] }
end
puts "Verified #{art['people'].size} character designs and #{species.size} Pokémon forms."
