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
layouts=JSON.parse(File.read(File.join(__dir__,'tv_sheets.json'))).values.flatten
raise 'Incomplete chibi turnarounds' unless layouts.sort==art['people'].keys.sort && layouts.uniq.size==layouts.size
art['mon'].each do |k,v|
  %w[icons plates].each { |role| size(File.join(gallery,"#{role}/#{k}.png")) }
  raise k unless v['rect'].size==4 && v['rect'].all? { |x,y,w,h| w>0 && h>0 && x+w<=v['w'] && y+h<=v['h'] }
end
# Check every frame, including a changed lens during a native attack. A species
# has one physical size in all directions. Body-length entries use their chain.
lengths=%w[arbok gyarados onix rayquaza]
art['mon'].each do |id,entry|
  rise=entry.fetch('rise'); metres=entry.fetch('dm')/10.0
  raise "Invalid upright measure for #{id}" unless rise>0 && (lengths.include?(id) || (rise-metres).abs<0.0001)
  mon.each do |clip|
    frames=entry.fetch('frames').fetch(clip.to_s)
    raise "Missing lens for #{id}/#{clip}" unless frames.size==4*Azure::Motion::COUNTS.fetch(clip) &&
      frames.all? { |x,y,w,h,unit| x>=0 && y>=0 && w>0 && h>0 && x+w<=entry['w'] && y+h<=entry['h'] && unit.finite? && unit>0 }
  end
  n=Azure::Motion::COUNTS.fetch(:idle)
  side=entry['frames']['idle'].slice(n,n).map { |_,_,_,h,unit| h*unit }.sort
  raise "Scale drift in #{id}" unless ((side[(n-1)/2]+side[n/2])/2-rise).abs<0.001
end
art['people'].each { |id,e| raise "Missing stature #{id}" unless e['stand'].size==3 && e['stand'].all?(&:positive?) && e.fetch('head').between?(0.34,0.55) }
slots=art.fetch('page_frames')
[[art['people'],'people',3,human],[art['mon'],'mon',4,mon]].each do |entries,group,rows,moves|
  entries.each do |id,e|
    moves.each do |clip|
      n=Azure::Motion::COUNTS.fetch(clip)
      rows.times do |d|
        (0...n).step(slots) do |first|
          w=e['w']*[slots,n-first].min;h=e['h']*3/2+4*((e['h']*0.32).ceil+4)
          path=File.join(gallery,'rig',group,id,"#{clip}-#{d}-#{first/slots}.png")
          raise "Incomplete animation page #{path}" unless size(path)==[w,h]
        end
        next unless group=='mon'
        detail=e.fetch('detail');side=detail.fetch('side');per=detail.fetch('perPage')
        raise "Undersampled #{id}" if side<320 || (id=='arceus' && side<900)
        (0...n).step(per) do |first|
          x,y,w,h=detail.fetch('pages').fetch(clip.to_s)[d].fetch(first/per)
          path=File.join(gallery,'detail',id,"#{clip}-#{d}-#{first/per}.png")
          raise "Invalid colour page #{path}" unless x>=0 && y>=0 && x+w<=side && y+h<=side && size(path)==[w*[per,n-first].min,h]
        end
      end
    end
  end
end
puts "Verified animation sheets for #{art['people'].size} characters and #{species.size} Pokémon forms."
