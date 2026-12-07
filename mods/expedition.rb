# Loaded by Reborn's own ScriptLoader after its data and native Ruby bindings.
%w[catalog world sim journey battle contours canvas landscape vfx hud menus scene city/topology city/chapters city/run city/contests city/dialogue city/streets city/clues city/map city/ui city/compass city/planet city/kanto/actors city/kanto/library city/kanto/portraits city/kanto/view].each do |name|
  require File.expand_path("Expedition/#{name}.rb")
end

alias azure_classic_title pbCallTitle
def pbCallTitle
  $DEBUG ? azure_classic_title : Azure::Scene.new
end
