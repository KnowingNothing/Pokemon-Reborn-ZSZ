module RebornTask
  # Only present inside the temporary build. The sandbox is a sibling of the .app.
  STAGING = File.expand_path('../../..', Dir.pwd)
  PROFILE = File.join(STAGING,'profile')
  raise 'Invalid test environment' unless File.realpath(PROFILE) == PROFILE &&
    File.basename(STAGING).start_with?("stage-")
  module Profile
    def data_directory
      RebornTask::PROFILE
    end
  end
end
System.singleton_class.prepend(RebornTask::Profile)
