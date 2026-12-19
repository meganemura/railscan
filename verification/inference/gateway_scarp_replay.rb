# frozen_string_literal: true
# Replay off/on/off with the same already booted synthetic fixture.
ENV["SIGFACTORY_CHECKER"] = "scarp"
ENV["SIGFACTORY_LAST_STATEMENT"] = "1"
require "test_helper"
require_relative "gateway_scarp"
raise unless Sigfactory::ScarpProject.available?
Sigfactory::ScarpProject.prepend(GatewayScarp)
dir = ENV.fetch("PROBE_DIR")
facts = File.join(dir,".sigfactory/facts.json")
raise unless File.read(File.join(dir,"app/models/order.rb")).include?("def report_passthrough(value)")
log = File.join(dir,"gateway-#{Process.pid}.jsonl")
$stdout.sync = true
get = -> { File.readlines(File.join(dir,"sig/sigfactory/order.rbs")).grep(/def report_/) }
before = get.call
boot = Digest::SHA256.file(facts).hexdigest
[true,false].each do |enabled|
  Thread.current[:gateway_table] = enabled && GatewayBoot.table(Sigfactory::Facts.load(facts),Shop.declarations)
  Thread.current[:gateway_log] = log
  Thread.current[:gateway_boot] = boot
  FileUtils.rm_f(File.join(dir,Sigfactory::Workspace::RESULTS))
  status,out,err = Shop.sigfactory(dir,"rbs")
  raise [status,out,err].inspect unless status.zero?
  raise unless Digest::SHA256.file(facts).hexdigest == boot
  puts JSON.generate(enabled:,boot:,text:get.call)
end
raise unless get.call == before
puts File.readlines(log).uniq if File.exist?(log)
