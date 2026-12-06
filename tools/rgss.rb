# A text representation of the RPG Maker XP objects in the local release.
# Only pass trusted, locally installed .rxdata files to Marshal.load.
require 'json'
require 'base64'
module RPG
  class Map; end
  class MapInfo; end
  class Event
    class Page
      class Condition; end
      class Graphic; end
    end
  end
  class System
    class TestBattler; end
    class Words; end
  end
  class AudioFile; end
  class CommonEvent; end
  class EventCommand; end
  class MoveCommand; end
  class MoveRoute; end
  class Tileset; end
end

# RGSS stores Table, Tone and Color with its own _dump protocol.
class PackedValue
  attr_reader :bytes
  def initialize(bytes)
    @bytes = bytes
  end
  def self._load(bytes)
    new(bytes)
  end
  def _dump(_level)
    @bytes
  end
end
class Table < PackedValue; end
class Color < PackedValue; end
class Tone < PackedValue; end

module RGSS
  CLASSES = [RPG::Map, RPG::MapInfo, RPG::Event, RPG::Event::Page,
    RPG::Event::Page::Condition, RPG::Event::Page::Graphic,
    RPG::System, RPG::System::TestBattler, RPG::System::Words, RPG::AudioFile,
    RPG::CommonEvent, RPG::EventCommand, RPG::MoveCommand, RPG::MoveRoute, RPG::Tileset
  ].map { |k| [k.name, k] }.to_h.freeze
  SHORT = %w[RPG::EventCommand RPG::MoveCommand RPG::Event::Page::Condition
             RPG::Event::Page::Graphic RPG::AudioFile RPG::MapInfo].freeze
  module_function

  def encode(value)
    case value
    when Table
      dim,x,y,z,n = value.bytes.unpack('V5')
      raise 'invalid table size' unless x*y*z == n && value.bytes.bytesize == n*2+20
      rows = value.bytes.byteslice(20,n*2).unpack('s<*')
      layers = n.zero? ? [] : rows.each_slice(x).each_slice(y).to_a
      {'_type'=>'Table','dim'=>dim,'width'=>x,'height'=>y,'depth'=>z,'layers'=>layers}
    when Tone, Color
      raise 'invalid color' unless value.bytes.bytesize == 32
      {'_type'=>value.class.name,'values'=>value.bytes.unpack('E4')}
    when String
      return value if value.encoding == Encoding::UTF_8 && value.valid_encoding?
      # Old maps contain raw bytes. Keep readable ASCII when possible.
      if value.ascii_only?
        value.dup.force_encoding('UTF-8')
      else
        {'_type'=>'bytes','encoding'=>value.encoding.name,'base64'=>Base64.strict_encode64(value)}
      end
    when Symbol
      {'_type'=>'symbol','value'=>value.to_s}
    when Integer, Float, TrueClass, FalseClass, NilClass then value
    when Array then value.map { |v| encode(v) }
    when Hash
      raise 'non-integral map index' unless value.keys.all? { |k| k.is_a?(Integer) }
      value.each_with_object({}) { |(k,v),h| h[k.to_s] = encode(v) }
    else
      kind = value.class.name
      raise "unknown RGSS object: #{kind}" unless CLASSES.key?(kind)
      value.instance_variables.each_with_object({'_type'=>kind}) { |k,h|
        h[k.to_s[1..-1]] = encode(value.instance_variable_get(k))
      }
    end
  end

  # Reuse matching subtrees so that unedited event objects retain aliasing
  # and their original encodings. Restrict the classes that can be created.
  def decode(node, old = nil, old_json = nil)
    return old if old_json && old_json == node
    case node
    when Hash
      type = node['_type']
      case type
      when 'Table'
        d,x,y,z,layers = node.values_at('dim','width','height','depth','layers')
        valid = (1..3).include?(d) && [x,y,z].all? { |v| v.is_a?(Integer) && v.between?(0, 65_535) }
        raise 'invalid Table dimensions' unless valid && x*y*z <= 20_000_000
        unless x*y*z == 0 && layers.empty?
          raise 'incorrect layer count' unless layers.size == z
          layers.each do |layer|
            raise 'incorrect row count' unless layer.size == y
            layer.each do |row|
              raise 'incorrect row width' unless row.size == x
              raise 'tile ID out of range' unless row.all? { |id| id.is_a?(Integer) && id.between?(-32_768,32_767) }
            end
          end
        end
        Table.new([d,x,y,z,x*y*z].pack('V5') + layers.flatten.pack('s<*'))
      when 'Tone','Color'
        values = node.fetch('values')
        raise 'expected 4 channels' unless values.length == 4
        (type == 'Tone' ? Tone : Color).new(values.pack('E4'))
      when 'symbol' then node.fetch('value').to_sym
      when 'bytes' then Base64.strict_decode64(node.fetch('base64')).force_encoding(node.fetch('encoding'))
      when nil
        old, old_json = nil,nil unless old.is_a?(Hash)
        node.each_with_object({}) do |(k,v),h|
          key = Integer(k,10)
          h[key] = decode(v,old && old[key],old_json && old_json[k])
        end
      else
        klass = CLASSES.fetch(type)
        old, old_json = nil,nil unless old.instance_of?(klass)
        obj = klass.allocate
        node.each do |k,v|
          next if k == '_type'
          name = '@' + k
          obj.instance_variable_set(name,decode(v,old && old.instance_variable_get(name),old_json && old_json[k]))
        end
        obj
      end
    when Array
      old, old_json = nil,nil unless old.is_a?(Array)
      node.each_with_index.map { |v,i| decode(v,old && old[i],old_json && old_json[i]) }
    else node
    end
  end

  # Keep one event command or one tile row per line for searchable git diffs.
  def json(value, level=0)
    pad = '  ' * level
    sub = pad + '  '
    case value
    when Hash
      return JSON.generate(value) if value.empty? || SHORT.include?(value['_type'])
      parts = value.map { |k,v| sub + JSON.generate(k) + ': ' + json(v,level+1) }
      "{\n" + parts.join(",\n") + "\n#{pad}}"
    when Array
      return JSON.generate(value) if value.empty? || value.all? { |v| v.is_a?(Numeric) }
      parts = value.map { |v| sub + json(v,level+1) }
      "[\n" + parts.join(",\n") + "\n#{pad}]"
    else JSON.generate(value)
    end
  end

  def validate(name,node)
    return unless name =~ /\AMap\d+\z/
    raise 'expected RPG::Map' unless node.fetch('_type') == 'RPG::Map'
    t = node.fetch('data')
    raise 'map and tile dimensions differ' unless t.values_at('width','height') == node.values_at('width','height')
    node.fetch('events').each do |id,ev|
      raise "event ID mismatch #{id}" unless ev['id'].to_s == id && ev['_type'] == 'RPG::Event'
      ev.fetch('pages').each do |page|
        raise 'invalid event page' unless page['_type']=='RPG::Event::Page' && page['list'].is_a?(Array)
        page['list'].each do |c|
          raise 'malformed event command' unless c['_type']=='RPG::EventCommand' &&
            c['code'].is_a?(Integer) && c['indent'].is_a?(Integer) && c['parameters'].is_a?(Array)
        end
      end
    end
  end

  def dump(name,node,original=nil)
    validate(name,node)
    before = original && encode(original)
    bytes = Marshal.dump(decode(node,original,before))
    raise 'RXDATA value mismatch after reloading' unless encode(Marshal.load(bytes)) == node
    bytes
  rescue => e
    raise "#{name} — #{e.message}"
  end
end
