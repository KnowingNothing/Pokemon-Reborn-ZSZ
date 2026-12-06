require_relative 'rgss'
require 'digest'
require 'zlib'
require 'fileutils'

module ProjectData
  CATALOG = {1=>'species', 2=>'kinds', 3=>'entries', 4=>'forms', 5=>'moves',
    6=>'move_descriptions', 7=>'items', 8=>'item_descriptions', 9=>'abilities',
    10=>'ability_descriptions', 11=>'types', 12=>'trainer_classes', 13=>'trainer_names',
    15=>'ace_speech', 16=>'defeat_speech', 17=>'regions', 18=>'places',
    19=>'place_descriptions', 20=>'map_names', 22=>'script_texts',
    48=>'map_labels', 49=>'ui_labels', 50=>'natures'}.freeze
  WORLD = /\A(?:Map[0-9]{3,}|MapInfos|CommonEvents|System|Tilesets)\z/
  module_function
  def sha(path)
    Digest::SHA256.file(path).hexdigest
  end
  def read_json(path)
    JSON.parse(File.read(path,encoding:'UTF-8'))
  rescue JSON::ParserError => e
    raise "JSON: #{path}: #{e.message[0,200]}"
  end
  def create(path,value)
    File.open(path,'wx'){|f| f.write(value)}
  end

  def export
    # One-time importer. Never replace edits.
    abort 'already exported' if File.exist?('tools/baseline.json') || !Dir['world/*.json','zh/maps/*.json','zh/*.json'].empty?
    boots = Marshal.load(File.binread('game/Data/Scripts.rxdata'))
    raise 'unsupported boot format' unless boots.size == 1
    create('game/boot.rb',Zlib::Inflate.inflate(boots.first[2]))
    manifest = {'world'=>{},'scripts'=>{}}
    files = Dir['game/Data/*.rxdata'].sort.select { |path| File.basename(path,'.rxdata') =~ WORLD }
    files.each do |path|
      name = File.basename(path,'.rxdata')
      data = RGSS.encode(Marshal.load(File.binread(path)))
      file = "world/#{name}.json"
      create(file,RGSS.json(data)+"\n")
      manifest['world'][name] = [sha(file),sha(path)]
    end
    # Record official data-script checksums to detect when recompilation is needed.
    Dir['game/Scripts/**/*.rb'].sort.each { |fn| manifest['scripts'][fn.sub('game/','')] = sha(fn) }
    if File.file?('game/patch/Data/reborn_zh.dat')
      src = Marshal.load(File.binread('game/patch/Data/reborn_zh.dat'))
      manifest['zh_slots'] = src[0].size
      src[0].each_with_index do |entries,id|
        next if entries.nil?
        create("zh/maps/Map%03d.json" % id,JSON.pretty_generate(entries)+"\n")
      end
      CATALOG.each { |num,key| create("zh/#{key}.json",JSON.pretty_generate(src.fetch(num))+"\n") }
    end
    create('tools/baseline.json',JSON.pretty_generate(manifest)+"\n")
    puts "导出 #{files.length} 份地图和公共数据，#{src ? src[0].compact.size : 0} 份简中剧情词库。"
  end

  def dictionary(path)
    list = read_json(path)
    raise "Expected text translations in #{path}" unless list.is_a?(Hash) && list.values.all? { |s| s.is_a?(String) }
    list
  end
  def strings(manifest,zh)
    result = Array.new(CATALOG.keys.max+1)
    result[0] = Array.new(manifest.fetch('zh_slots'))
    CATALOG.each do |num,key|
      file = File.join(zh,"#{key}.json")
      result[num] = num == 20 ? read_json(file) : dictionary(file)
    end
    raise 'map_names must be an array' unless result[20].is_a?(Array)
    Dir[File.join(zh,'maps','*.json')].sort.each do |path|
      name = File.basename(path,'.json')
      m = /\AMap([0-9]{3,5})\z/.match(name)
      raise "bad map catalogue #{path}" unless m && name == ('Map%03d' % m[1].to_i)
      result[0][m[1].to_i] = dictionary(path)
    end
    result
  end

  def process(modified_only:,dest: nil, world: 'world',zh: 'zh')
    manifest = read_json('tools/baseline.json')
    baseline = manifest.fetch('world')
    files = Dir[File.join(world,'*.json')].sort
    missing = baseline.keys - files.map { |p| File.basename(p,'.json') }
    abort "Missing world files: #{missing.first(4).inspect}" unless missing.empty?
    count = 0
    files.each do |path|
      name = File.basename(path,'.json')
      raise "unknown file #{path}" unless name =~ WORLD
      original_source,original_data = baseline[name]
      source_path = File.join('game','Data',name+'.rxdata')
      changed = original_source != sha(path)
      if original_data && sha(source_path) != original_data
        raise "Binary base changed: #{source_path}. Edit world/#{name}.json instead."
      end
      next if !changed && modified_only
      target = read_json(path)
      original = original_data && Marshal.load(File.binread(source_path))
      raise "#{name}: source mismatch" if !changed && RGSS.encode(original) != target
      # Force a full independent round trip in the check; preserve unedited
      # objects and string encodings from the shipped data when building.
      bytes = RGSS.dump(name,target,dest ? original : nil)
      if dest && changed
        File.binwrite(File.join(dest,'Data',name+'.rxdata'),bytes)
      end
      count += 1
    end
    localized = strings(manifest,zh) if manifest.key?('zh_slots')
    bin = Marshal.dump(localized)
    raise 'translation round trip failed' unless Marshal.load(bin) == localized
    if dest
      FileUtils.mkdir_p(File.join(dest,'patch/Data'))
      File.binwrite(File.join(dest,'patch/Data/reborn_zh.dat'),bin) if localized
      base = Marshal.load(File.binread('game/Data/Scripts.rxdata'))
      raise 'unsupported bootstrap' unless base.length == 1
      code = File.read(File.join(dest,'boot.rb'),encoding:'UTF-8')
      base[0][2] = Zlib::Deflate.deflate("load 'dev_guard.rb'\n"+code)
      File.binwrite(File.join(dest,'Data/Scripts.rxdata'),Marshal.dump(base))
      puts "已重建 #{count} 份改过的地图或系统数据，以及#{localized ? "简中词库和" : ""}启动脚本。"
    else
      puts "已检查 #{count} 份地图与公共数据的结构、序列化和回读。"
      puts "简中剧情词库 #{localized[0].compact.size} 份，通用文本分类 #{CATALOG.length} 个。" if localized
    end
  end
end

if $PROGRAM_NAME == __FILE__
  case ARGV.shift
  when 'export'
    ProjectData.export
  when 'check'
    ProjectData.process(modified_only:false,world:ARGV[0] || 'world',zh:ARGV[1] || 'zh')
  when 'build'
    game,world,zh = ARGV
    # A build must only write into a staged copy under build/.
    raise 'unsafe build destination' unless File.realpath(game).start_with?(File.realpath(File.join(__dir__,'../build'))+'/') &&
      File.basename(game)=='Game' && File.basename(File.dirname(game))=='Contents'
    ProjectData.process(modified_only:true,dest:game,world:world,zh:zh)
  else
    abort 'use ./dev build or ./dev check'
  end
end
