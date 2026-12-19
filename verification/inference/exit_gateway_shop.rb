# frozen_string_literal: true
# Compare fresh Steep decisions in an invented app. No app declarations
# for these methods. The receiver premise is conditional on boot dispatch.
ENV["SIGFACTORY_CHECKER"] = "steep"
ENV["SIGFACTORY_LAST_STATEMENT"] = "1"
require "test_helper"
require_relative "exit_gateway"
require_relative "gateway_fixture"
Sigfactory::Project.prepend(ExitGateway)
$stdout.sync = true
Dir.mktmpdir do |dir|
  GatewayFixture.write(dir)
  boots = []
  log = File.join(dir,"trace.jsonl")
  values = [false,true,false].map do |enabled|
    facts_path = File.join(dir,".sigfactory/facts.json")
    table = enabled && GatewayBoot.table(Sigfactory::Facts.load(facts_path),Shop.declarations)
    owners = enabled && GatewayBoot.getters(table)
    Thread.current[:gateway_owners] = owners
    Thread.current[:gateway_table] = table
    Thread.current[:gateway_boot] = enabled && Digest::SHA256.file(facts_path).hexdigest
    Thread.current[:gateway_log] = enabled && log
    FileUtils.rm_f(File.join(dir,Sigfactory::Workspace::RESULTS))
    status,out,err = Shop.sigfactory(dir,"rbs")
    raise [status,out,err].inspect unless status.zero?
    text = File.readlines(File.join(dir,"sig/sigfactory/order.rbs")).grep(/def report_/)
    boots << Digest::SHA256.file(facts_path).hexdigest
    puts JSON.generate(owners:,text:,boot:Digest::SHA256.file(File.join(dir,".sigfactory/facts.json")).hexdigest)
    text
  end
  puts File.readlines(log).uniq if File.exist?(log)
  raise unless boots.uniq.one?
  raise unless values.all? { _1.size == 4 } && values.first == values.last
  raise unless values.first.all? { _1.end_with?("-> untyped\n") }
  holds = values[1].to_h { |line| [line[/def (\w+):/,1],line.split(" -> ").last.strip] }
  raise holds.inspect unless holds == {
    "report_copy"=>"::ActiveModel::Error","report_total"=>"::ActiveModel::Error",
    "report_optional"=>"(::ActiveModel::Error | bool)","report_passthrough"=>"untyped"
  }
  evidence = File.readlines(log).map { JSON.parse(_1) }
  raise if evidence.empty? || evidence.any? { _1.fetch("boot") != boots.first }
end
