require "json"
require "tmpdir"
require "fileutils"
out = ARGV.fetch(0)
dir = "#{out}/sig/sigfactory"
scripts = File.expand_path("..",__dir__)
system(RbConfig.ruby,"#{__dir__}/notifications53.rb",out,exception:true)
%w[telebugs pushover].each { |file| FileUtils.cp("tmp/pre-notify52/#{file}.rbs",dir) }
system(RbConfig.ruby,"#{scripts}/lb_recursive_fetch.rb","tmp/ix136/extras/sponge.rb","tmp/pre-notify52/sponge.rbs","#{dir}/sponge.rbs",exception:true)
FileUtils.mv("#{dir}/sponge.rbs.json","#{out}/sponge54-proof.json")
held = JSON.parse(File.read("#{out}/notify-owners53.json")).fetch("held")
fetch = JSON.parse(File.read("#{out}/sponge54-proof.json")).fetch("rows").find { |r| r["name"] == "fetch" }
held << "finite_fetch" unless fetch.fetch("lost").empty?
%w[message mod_mail_message].each do |key|
  held << "#{key}_recipient_is_user" if held.intersect?([key,"closed_helpers","closed_perform","standard_associations","gid"])
end
Dir.mktmpdir do |tmp|
  target = "#{tmp}/push"
  system({"HOLD"=>held.join(",")},RbConfig.ruby,"#{scripts}/lb_job_rescue.rb","tmp/ix136",dir,target,exception:true)
  Dir["#{target}/*.rbs"].each { |p| FileUtils.cp(p,dir) }
  FileUtils.cp("#{target}.json","#{out}/notify54-proof.json")
end
