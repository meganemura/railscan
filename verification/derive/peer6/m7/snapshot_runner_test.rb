require "open3"
require "json"
require "digest"
require "tmpdir"

Dir.mktmpdir do |root|
  Dir.chdir(root) do
    Dir.mkdir("config")
    File.write("config/application.rb",<<~APP)
      require "rails"
      require "action_controller/railtie"
      class SnapshotDemo < Rails::Application
        config.eager_load = false
        config.secret_key_base = "x"*64
        config.logger = Logger.new(nil)
      end
    APP
    File.write("config/environment.rb","require_relative 'application'\nRails.application.initialize!\n")
    File.write("run.rb",<<~SCRIPT)
      APP_PATH = File.expand_path("config/application", __dir__)
      require "rails/commands"
    SCRIPT
    File.write("runner.rb",<<~SCRIPT)
      require "json"
      require #{File.join(__dir__,"helper_fixture.rb").inspect}
      class DemoController < ActionController::Base
        helper HelperFixture
      end
      file,request = ARGV
      raise unless ARGV.size==2 && File.read(request)=="fixture"
      method = {name:"heading",visibility:"public",singleton:false}
      File.write(file,JSON.generate({sigfactory:69,views:[{owner:"::DemoController",helpers:["HelperFixture"]}],
        namespaces:[{name:"HelperFixture",defined_methods:[method]}]}))
    SCRIPT
    File.write("request","fixture")
    def invoke(*args)
      output,ok = Open3.capture2e({"SIGFACTORY_VIEW_SNAPSHOT"=>File.absolute_path("side.json")},
        RbConfig.ruby,"run.rb","runner",*args)
      raise output[0,600] unless ok.success?
    end
    invoke("runner.rb","base","request")
    raise if File.exist?("side.json")
    invoke(File.join(__dir__,"view_snapshot.rb"),File.absolute_path("runner.rb"),"copy","request")
    raise unless File.binread("copy")==File.binread("base")
    report = JSON.load_file("side.json")
    raise unless report["facts"]==Digest::SHA256.file("copy").hexdigest && report["rows"].one? &&
      report["rows"].first.take(5)==%w[DemoController HelperFixture heading match heading]
    puts report
  end
end
