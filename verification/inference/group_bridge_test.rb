# frozen_string_literal: true
require_relative "group_bridge"
require_relative "group_bridge_check"
require "tmpdir"
out = ARGV.fetch(0)
root = "#{out}/overlay"
[ENV.fetch("SIGFACTORY_CHECKER")].each do |checker|
  started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
  report_path = Dir["#{out}/#{checker}-control/*/report.json"].max_by { |p| File.basename(File.dirname(p)).to_i }
  report = JSON.parse(File.read(report_path))
  prior = File.join(File.dirname(report_path),"sig")
  boot = report.fetch("facts_sha")
  key = ["::Order",false,"summary_for"]
  path = "app/models/order.rb"
  sha = report.fetch("sources").fetch(path)
  loc = report.fetch("positions").find { |(p,_,_,op),*| p == path && op == "group" }.first
  target = "::LineItem::ActiveRecord_Relation#group"
  edge = {"site"=>[path,sha,*loc.drop(1)],"hold"=>[],"candidates"=>[target]}
  type = "::Hash[::Integer, ::Integer]"
  plan = {"key"=>key,"path"=>path,"sha"=>sha,"type"=>type,"group"=>[":quantity"],"edges"=>[edge,nil],
          "ids"=>[target,"group-result:::LineItem","count","column:::LineItem.quantity"]}
  delivery = {"verified"=>false,"rename"=>false,"boot"=>boot,"plans"=>[plan],"edits"=>[[key,nil,type]],"assumes"=>["synthetic sync relation"]}
  index = {"boot"=>boot,"rows"=>[edge]}
  methods = {"boot"=>boot,"methods"=>[{"key"=>key,"result"=>nil}]}
  Dir.mktmpdir do |dir|
    files = %w[delivery index methods].map { "#{dir}/#{_1}.json" }
    [index,methods].each_with_index do |data,i|
      File.write(files[i+1],JSON.generate(data))
      delivery[%w[index methods][i]] = Digest::SHA256.file(files[i+1]).hexdigest
    end
    File.write(files.first,JSON.generate(delivery))
    values,trace = GroupBridge.run(root,prior,report_path,*files)
    expected = {["::TotalsController",:return,:visible]=>"(::Hash[::Integer, ::Integer])?",["::TotalsController",:return,:count_for]=>"::Integer"}
    raise values.inspect unless values == expected
    GroupBridgeCheck.run(root,prior,report,values)
    p [checker,Process.clock_gettime(Process::CLOCK_MONOTONIC)-started,File.read("/proc/self/status")[/^VmHWM:.*$/]]
    raise unless trace.first[:origins].first[:origin][:upstream][:ids] == plan["ids"]
    File.write(files.last,"{}")
    raise unless GroupBridge.run(root,prior,report_path,*files).first.empty?
    puts "#{checker}: #{values.inspect}"
  end
  [delivery.merge("boot"=>"old"),delivery.merge("edits"=>[]),delivery.merge("plans"=>[plan,plan]),
   delivery.merge("plans"=>[plan.merge("sha"=>"stale")]),delivery.merge("plans"=>[plan.merge("ids"=>[])])].each do |changed|
    raise unless GroupBridge.solve(root,prior,report,changed,index,methods).first.empty?
  end
end
