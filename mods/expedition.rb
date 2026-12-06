# Loaded by Reborn's own ScriptLoader after its data and native Ruby bindings.
%w[catalog world sim journey battle contours canvas landscape vfx hud menus scene].each do |name|
  require File.expand_path("Expedition/#{name}.rb")
end

alias azure_classic_title pbCallTitle
def pbCallTitle
  $DEBUG ? azure_classic_title : Azure::Scene.new
end
