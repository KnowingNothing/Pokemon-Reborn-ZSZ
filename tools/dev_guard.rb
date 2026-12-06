# Runs before any Reborn script can read or write a save or start an updater.
module RebornDev
  PROFILE = 'Pokemon Reborn ZSZ Dev'
  def self.check_profile
    actual = File.realpath(System.data_directory)
    root = File.realpath(File.expand_path('~/Library/Application Support'))
    expected = File.join(root, PROFILE)
    raise "Unsafe profile: #{actual} (expected #{expected})" unless actual == expected
  end
  module NoUpdates
    def shouldUseBuiltInUpdater?
      false
    end
  end
  module DevTitle
    def set_window_title(text)
      super("ZSZ 开发版  |  #{text}")
    end
  end
end
RebornDev.check_profile
System.singleton_class.prepend(RebornDev::DevTitle)
class Updater
  singleton_class.prepend(RebornDev::NoUpdates)
end
# Each native test or compilation gets its own temporary profile, even for
# script-load-time battle logs. Normal developer builds never include this file.
load 'dev_task_guard.rb' if File.file?('dev_task_guard.rb')
