require "tmpdir"
require "fileutils"
require "json"
require "rbconfig"
root,out = ARGV
Dir.mktmpdir do |tmp|
  FileUtils.mkdir_p("#{tmp}/app")
  FileUtils.cp_r("#{root}/app/controllers","#{tmp}/app")
  %w[report impact routes].each { FileUtils.cp("#{out}/#{_1}.json",tmp) }
  run = lambda do
    raise unless system(RbConfig.ruby,"#{__dir__}/memo.rb",tmp,tmp,out:File::NULL)
    JSON.parse(File.read("#{tmp}/memo.json"))["added"].map { _1["ivar"] }.sort
  end
  original = run.call
  original.each do |key|
    File.write("#{tmp}/app/controllers/extra_controller.rb",<<~RUBY)
      class ExtraController < ApplicationController
        prepend_before_action :replace
        def replace
          #{key} = 1
        end
      end
    RUBY
    raise unless run.call == original - [key]
  end
  p original
end
