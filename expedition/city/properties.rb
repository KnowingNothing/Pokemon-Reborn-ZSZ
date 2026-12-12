module Azure
  module City
    House=Struct.new(:id,:zone,:x,:y,:w,:h,:kind,:title,:resident,:clue,:account)
    # Project the two moving leaves onto the upright facade. Both the click
    # area and the aperture in neighbouring foregrounds use this rectangle.
    def self.door_size(w,h)
      half=[w*0.14,h*0.125].min
      [half,[h*0.67*0.81,half*2.9*Math.cos(0.59)].min]
    end
    HOUSES={}
    File.foreach(File.join(__dir__,'addresses.txt'),encoding:'UTF-8') do |line|
      next if line.strip.empty? || line.start_with?('#')
      parts,title,who,clue,words=line.strip.split('|')
      z,x,y,w,h,k,id=parts.split;z,x,y,w,h=[z,x,y,w,h].map(&:to_i)
      id||="home-#{z}-#{x}-#{y}"
      raise "重复门牌 #{id}" if HOUSES.key?(id)
      HOUSES[id]=House.new(id,z,x,y,w,h,k,title,who,clue,words)
    end
    STREETS=HOUSES.values.group_by(&:zone)
    LINKS={}
    File.foreach(File.join(__dir__,'house_links.txt'),encoding:'UTF-8') do |line|
      next if line.strip.empty? || line.start_with?('#')
      from,to,words=line.strip.split('|')
      src,dst=[from,to].map { |name| HOUSES.values.find { |h| h.title==name } || raise(name) }
      (LINKS[dst.id]||=[])<<[src.id,words]
    end
    ISLAND_HOMES={}
    File.foreach(File.join(__dir__,'island_homes.txt'),encoding:'UTF-8') do |line|
      next if line.strip.empty? || line.start_with?('#')
      parts,title,who,clue,words=line.strip.split('|')
      z,x,y,prop,kind=parts.split
      id="island-#{prop}-#{x}-#{y}"
      h=House.new(id,z.to_i,x.to_i,y.to_i,nil,nil,kind,title,who,clue,words)
      ISLAND_HOMES[[h.x,h.y]]=h
    end
    ALL_HOMES=HOUSES.merge(ISLAND_HOMES.values.map { |h| [h.id,h] }.to_h)
  end
end
