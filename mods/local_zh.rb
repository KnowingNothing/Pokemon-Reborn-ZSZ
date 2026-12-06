# Personal Simplified Chinese mod for the release build of Pokémon Reborn 19.5.43.
# All map and combat logic remains in the shipped Scripts folder.
module RebornLocal
  FONT = "Reborn Han"
  PATH = "patch/Data/reborn_zh.dat"
  class << self
    attr_accessor :active, :original, :sources, :labels
  end
  self.sources = {}
  self.labels = {}

  module NewProfile
    def initialize
      super
      @screensize = 3
      @discordRPC = 0
    end
  end
  module FontNames
    def name=(value)
      str = Array(value).join(" ")
      str.match?(/pok[eé]mon|power (?:green|red)|arial/i) ? super(RebornLocal::FONT) : super
    end
  end

  # Keep track of each actual source string, before the map interpreter adds a
  # trailing wait marker. A small buffer also survives the separate choice calls.
  def self.remember(target, source)
    return unless active && target && source && target != source
    k = target.sub(/[\s\x01]+$/, "")
    sources.delete(k)
    sources.shift if sources.length >= 48
    sources[k] = source
  end

  module Dialogues
    def pbMessageDisplay(window, text, *args, **kwargs, &block)
      previous = RebornLocal.original
      if RebornLocal.active
        raw = text.sub(/[\s\x01]+$/, "")
        translated = RebornLocal.sources[raw]
        # Literal script calls which never went through _INTL.
        if !translated && raw.match?(/[a-zA-Z]/) && !raw.match?(/\p{Han}/)
          alt = MessageTypes.getFromHash(22, raw)
          if alt != raw && !raw.empty?
            translated = raw
            text = alt + text[raw.length..-1]
          end
        end
        RebornLocal.original = translated
      end
      super(window, text, *args, **kwargs, &block)
    ensure
      RebornLocal.original = previous
    end
  end

  module Peek
    def update
      result = super
      if RebornLocal.original && !Input.text_input && Input.triggerex?(:V)
        RebornLocal.peek { super() }
      end
      result
    end
  end

  # Only render the original as plain text, never replay message controls.
  def self.peek
    s = original.gsub(/\\PN/i) { $Trainer ? $Trainer.name.to_s : "Trainer" }
    s.gsub!(/\\v\[(\d+)\]/i) { $game_variables ? $game_variables[$1.to_i].to_s : "" }
    s.gsub!(/\\n/i, " ")
    s.gsub!(/<[^>]+>|\\[a-z]+\[[^\]]*\]|\\[!|^.]|[\x00-\x1F]/i, " ")
    vp = Viewport.new(0, 0, Graphics.width, Graphics.height)
    vp.z = 9999999
    overlay = BitmapSprite.new(Graphics.width, Graphics.height, vp)
    b = overlay.bitmap
    b.font.name = FONT
    b.font.size = 29
    width = Graphics.width - 56
    rows = [""]
    s.split.each do |word|
      try = (rows.last + " " + word).strip
      if !rows.last.empty? && b.text_size(try).width > width
        rows << word
      else
        rows[-1] = try
      end
    end
    per_page = (Graphics.height - 94) / 28
    top = 0
    pages = (rows.length.to_f / per_page).ceil
    paint = lambda {
      show = rows.slice(top * per_page, per_page)
      height = 52 + 28 * show.length
      b.clear
      b.fill_rect(12,16,b.width-24,height, Color.new(23,28,44,249))
      b.fill_rect(12,16,4,height, Color.new(251,200,109))
      b.font.color = Color.new(251,200,109)
      b.font.size = 25
      hint = pages > 1 ? "原文  #{top+1} / #{pages}　↑ ↓ 翻页　松开 V 返回" : "英文原文　松开 V 返回"
      b.draw_text(28,20,width,28,hint)
      b.font.size = 29
      b.font.color = Color.new(246,246,250)
      show.each_with_index { |line,i| b.draw_text(28,52 + i*28,width,31,line) }
    }
    paint.call
    loop do
      Graphics.update
      yield
      break unless Input.pressex?(:V)
      prev = top
      top += 1 if Input.repeat?(Input::DOWN) && top + 1 < pages
      top -= 1 if Input.repeat?(Input::UP) && top > 0
      paint.call if top != prev
    end
  ensure
    overlay.dispose if overlay
    vp.dispose if vp
  end
end

PokemonOptions.prepend(RebornLocal::NewProfile)
LANGUAGES.replace([["简体中文", "reborn_zh.dat"], ["English", "messages.dat"]])
# The translation is matched to one game release. Keep the in-game updater from
# replacing it. No OS or network security settings are changed.
def Updater.shouldUseBuiltInUpdater?
  false
end

def pbLoadMessages(file)
  chinese = File.basename(file) == "reborn_zh.dat"
  data = MessageTypes.loadMessageFile(chinese ? RebornLocal::PATH : file)
  raise "Language data unavailable: #{file}" unless data
  RebornLocal.active = chinese
  RebornLocal.labels = chinese ? data[49] : {}
  RebornLocal.sources.clear
  RebornLocal.original = nil
  saveSettings if $Settings
  data
end

def pbChooseLanguage
  prev = ($Settings.language == 1 ? 1 : 0)
  Kernel.pbShowCommands(nil, LANGUAGES.map(&:first), prev+1, prev)
end

def pbSetLanguage
  $Settings.language = 0 unless [0,1].include?($Settings.language)
  pbLoadMessages("Data/" + LANGUAGES[$Settings.language][1])
end

Font.prepend(RebornLocal::FontNames)
Font.default_name = RebornLocal::FONT
def MessageConfig.pbGetSystemFontName
  return "Untitled1" if $game_switches && $game_switches[:Wing_Dings]
  RebornLocal::FONT
end
def pbSmallFontName
  MessageConfig.pbGetSystemFontName
end
def pbNarrowFontName
  MessageConfig.pbGetSystemFontName
end

# Patch only the three text-layout routines. Read the installed source locally.
# Allow line breaks before a Han character while keeping closing punctuation
# and wait tokens on the same line as the word they belong to.
layout_source = File.read("Scripts/DrawText.rb", encoding: "UTF-8")
layout_source.scan(/^def (?:getFormattedTextFast|getFormattedText|getLineBrokenChunks)\(.*?^end\b/m) do |routine|
  routine = routine.sub("if hadspace && !isspace") {
    'if (hadspace || (textchars[position].is_a?(String) && textchars[position].match?(/[\p{Han}（「《【“]/) && (position == 0 || !textchars[position-1].to_s.match?(/[（「《【“]/)))) && !isspace'
  }
  routine = routine.sub('textmsg.slice!(/\n|\S*\-+|(\S*([ \r\t\f]?))/)') {
    'textmsg.slice!(/\n|<[^>]+>|[\p{Han}][，。？！…、”》）]*|[^\s\p{Han}<]+[ \r\t\f]?|./)'
  }
  eval(routine, TOPLEVEL_BINDING, "DrawText_Chinese")
end

alias reborn_prezh_nature getNatureName
def getNatureName(nature)
  name = reborn_prezh_nature(nature)
  RebornLocal.active ? MessageTypes.getFromHash(50, name) : name
end

alias reborn_prezh_species getMonName
def getMonName(species,form=0)
  if RebornLocal.active
    return "尼多朗" if [:NIDORANmA,32].include?(species)
    return "尼多兰" if [:NIDORANfE,29].include?(species)
  end
  reborn_prezh_species(species,form)
end

alias reborn_prezh_map _MAPINTL
def _MAPINTL(id,*args)
  value = reborn_prezh_map(id,*args)
  if RebornLocal.active && value != args[0]
    raw = args[0].dup
    args.drop(1).each_with_index { |param,i| raw.gsub!("{#{i+1}}") { param.to_s } }
    RebornLocal.remember(value, raw)
  end
  value
end
Kernel.singleton_class.prepend(RebornLocal::Dialogues)
Input.singleton_class.prepend(RebornLocal::Peek)

# Literal labels on the ticket and controls page. Never change player names.
alias reborn_prezh_positions pbDrawTextPositions
def pbDrawTextPositions(bitmap, textpos)
  if RebornLocal.active
    textpos = textpos.map do |pos|
      s = pos[0]
      if s.is_a?(String) && (!$Trainer || $Trainer.name != s) &&
        (["ONE","SGL","Grandview Station","Keyboard Controls","Gamepad Controls"].include?(s) || s.include?(":  "))
        tr = RebornLocal.labels[Messages.stringToKey(s)]
        if tr
          pos = pos.dup
          pos[0] = tr
        end
      end
      pos
    end
  end
  reborn_prezh_positions(bitmap, textpos)
end

module RebornLocal::Buttons
  LABELS = [["战斗","背包","宝可梦","逃跑"],["战斗","背包","宝可梦","呼唤"],
            ["扔球","诱饵","石头","逃跑"],["战斗","扔球","宝可梦","逃跑"]]
  def refresh(index,mode=0)
    return super unless RebornLocal.active
    state = [index,mode,bitmap.object_id]
    return if @zh_state == state
    super
    (LABELS[mode.to_i] || LABELS[0]).each_with_index do |label,i|
      x = (i%2)*126
      y = (i<2 ? 6 : 48)
      (8..37).each { |row| bitmap.fill_rect(x+19,y+row,92,1,bitmap.get_pixel(x+18,y+row)) }
      bitmap.font.name = RebornLocal::FONT
      bitmap.font.size = 31
      bitmap.font.color = Color.new(23,28,40)
      bitmap.draw_text(x+13,y+9,106,32,label,1)
      bitmap.font.color = Color.new(253,253,255)
      bitmap.draw_text(x+12,y+7,106,32,label,1)
    end
    @zh_state = state
  end
end
CommandMenuButtons.prepend(RebornLocal::Buttons)

# Keep dense Han strokes clear at the game's native resolution.
MessageConfig::DARKTEXTBASE.set(37,43,56,255)
MessageConfig::DARKTEXTSHADOW.set(221,223,228,92)

alias reborn_prezh_shadow pbDrawShadowText
def pbDrawShadowText(b,x,y,w,h,s,base,shadow=nil,align=0)
  return reborn_prezh_shadow(b,x,y,w,h,s,base,shadow,align) unless b && s && base && RebornLocal.active
  w = b.text_size(s).width + 4 if w < 0
  h = b.text_size(s).height + 4 if h < 0
  if shadow
    b.font.color = shadow
    b.draw_text(x+1,y+1,w,h,s,align)
  end
  b.font.color = base
  b.draw_text(x,y,w,h,s,align)
end

# Draw the translated labels in memory, leaving the PNG files untouched.
module RebornLocal::Art
  def load_bitmap(filename,hue=0)
    if RebornLocal.active && filename.to_s.match?(%r{(?:Titles/start|Pictures/introTicket)(?:\.png)?$}i)
      key = [:local_chinese,filename,hue]
      cached = fromCache(key)
      if cached
        cached.addRef
        return cached
      end
      if filename.include?("Titles")
        b = BitmapWrapper.new(512,19)
        b.font.name = RebornLocal::FONT
        b.font.size = 21
        b.font.color = Color.new(247,248,251)
        b.draw_text(130,-3,252,18,"按 回 车 开 始",1)
      else
        src = super
        b = src.copy
        # Reuse a blank strip at the same height to retain the paper texture.
        [[109,181,74,20],[278,179,97,22],[110,228,51,20],
         [279,228,65,20],[111,251,57,21],[110,275,74,22],[278,275,69,24]].each do |x,y,w,h|
          (0...w).step(40) { |off| b.blt(x+off,y,src,Rect.new(197,y,[40,w-off].min,h)) }
        end
        b.fill_rect(109,28,294,26,Color.new(97,77,70))
        b.font.name = RebornLocal::FONT
        b.font.size = 26
        b.font.color = Color.new(248,243,219)
        b.draw_text(108,28,296,26,"乘 车 凭 证    ◆    开 往 重 生 市",1)
        b.font.size = 24
        b.font.color = Color.new(97,77,70)
        [[112,177,"姓名"],[282,177,"性别"],[112,226,"车次"],[282,226,"座位"],
         [112,251,"到站"],[112,275,"票种"],[282,275,"行程"]].each { |x,y,t| b.draw_text(x,y,63,24,t) }
        src.dispose
      end
      setKey(key,b)
      return b
    end
    super
  end
end
RPG::Cache.singleton_class.prepend(RebornLocal::Art)

# Keep the engine's raw map IDs and names for event logic. Translate on display.
module RebornLocal::Signpost
  def initialize(name, *args)
    name = MessageTypes.getFromHash(48,name) if RebornLocal.active
    super(name, *args)
  end
end
LocationWindow.prepend(RebornLocal::Signpost)

alias reborn_prezh_map_name pbGetMapNameFromId
def pbGetMapNameFromId(id)
  name = reborn_prezh_map_name(id)
  RebornLocal.active ? MessageTypes.getFromHash(48,name) : name
end

# Battle objects carry both a raw short name and a separate long display name.
module RebornLocal::BattleMove
  def name
    RebornLocal.move_label(super)
  end
  def getMoveUseName
    RebornLocal.move_label(super)
  end
end
def RebornLocal.move_label(s)
  return s unless active && s.is_a?(String)
  return "Z-" + MessageTypes.getFromHash(5,s[2..]) if s.start_with?("Z-")
  MessageTypes.getFromHash(5,s)
end
PokeBattle_Move.prepend(RebornLocal::BattleMove)

module RebornLocal::Types
  def load_bitmap(filename,hue=0)
    match = %r{Icons/type([A-Z]+)(?:\.png)?$}.match(filename.to_s) if RebornLocal.active
    if match && $cache && $cache.types[match[1].to_sym]
      key = [:type_chinese,filename,hue]
      cached = fromCache(key)
      if cached
        cached.addRef
        return cached
      end
      src = super
      b = src.copy
      col = src.get_pixel(6,4)
      b.fill_rect(2,3,60,22,Color.new(col.red*0.76,col.green*0.76,col.blue*0.76))
      text = getTypeName(match[1].to_sym)
      b.font.name = RebornLocal::FONT
      b.font.size = 27
      b.font.color = Color.new(33,35,41)
      b.draw_text(2,1,62,27,text,1)
      b.font.color = Color.new(255,255,255)
      b.draw_text(1,0,62,27,text,1)
      src.dispose
      setKey(key,b)
      return b
    end
    super
  end
end
RPG::Cache.singleton_class.prepend(RebornLocal::Types)

alias reborn_prezh_char drawSingleFormattedChar
def drawSingleFormattedChar(bitmap,ch)
  if RebornLocal.active && ch[8] && ch[9] && ch[16].to_i == 0 && !ch[5] &&
      ch[8].red+ch[8].green+ch[8].blue < 320
    ch = ch.dup
    ch[9] = nil
  end
  reborn_prezh_char(bitmap,ch)
end

module RebornLocal::OptionHelp
  def description
    msg = super
    if RebornLocal.active && msg.is_a?(String)
      return RebornLocal.labels.fetch(msg, msg)
    end
    msg
  end
end
EnumOption.prepend(RebornLocal::OptionHelp)
NumberOption.prepend(RebornLocal::OptionHelp)

# Retain readable Han names in the normal numbered save backups. Keep the
# game's filename whitelist and its backup / read / write logic intact.
save_source = File.read("Scripts/Save.rb", encoding: "UTF-8")
save_fn = save_source[/^def pbSave\(safesave = false\).*?^end\b/m]
if save_fn && save_fn.include?('/[^0-9A-Za-z ]/')
  save_fn = save_fn.gsub('/[^0-9A-Za-z ]/') { '/[^\p{Han}0-9A-Za-z ]/' }
  eval(save_fn, TOPLEVEL_BINDING, "Save_Chinese")
end
scene = save_source[/^class PokemonSaveScene\b.*?^end\b/m]
if scene
  scene = scene.sub('mapname = $game_map.name','mapname = pbGetMapNameFromId($game_map.map_id)')
  eval(scene, TOPLEVEL_BINDING, "SavePanel_Chinese")
end
