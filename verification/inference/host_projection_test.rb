# frozen_string_literal: true
require "prism"
require "json"
require_relative "host_projection"
root,full,out = ARGV
facts = JSON.parse(File.read("#{full}/facts.json"))
spaces = facts["namespaces"].group_by { _1["name"] }
entries = JSON.parse(File.read("#{out}/evidence.json"),symbolize_names:true)[:evidence]
derived = entries.select { _1[:origin][:witnesses] }
raise if derived.empty?
derived.each do |row|
  owner,_,name = row[:key]
  path = owner.gsub("::","/").gsub(/([a-z])([A-Z])/,'\1_\2').downcase
  tree = Prism.parse_file("#{root}/app/models/#{path}.rb")
  fn = tree.value.breadth_first_search { |n| Prism::DefNode === n && n.name.to_s == name }
  run = -> { HostProjection.derive(fn,owner,spaces,facts["models"],entries) }
  origin = run.call or raise
  raise unless HostProjection.result(origin) == "::String?"
  raise if HostProjection.result(origin,host:"Absent")
  origin[:witnesses].each do |w|
    host = w.fetch(:host)
    opts = {host:,loaded_column:true,stable_since_load:true}
    expected = w[:attribute]["null"] == false ? "::String" : "::String?"
    raise unless HostProjection.result(origin,**opts) == expected
    raise unless HostProjection.result(origin,**opts.merge(stable_since_load:false)) == "::String?"
    raise unless HostProjection.result(origin,**opts.merge(loaded_column:false)) == "::String?"
    attr = w[:attribute]
    old = attr.fetch("null")
    attr["null"] = true
    raise unless HostProjection.result(origin,**opts) == "::String?"
    attr["null"] = old
  end
  row[:origin][:witnesses].each do |w|
    model = facts["models"].find { _1["name"] == w[:host] }
    attr = model["attributes"].find { _1["name"] == w[:attribute][:name] }
    previous = attr["type"]
    attr["type"] = "Money"
    raise if run.call
    attr["type"] = previous
    methods = model["class_method_owners"]
    impl = methods.delete(fn.body.body.first.name.to_s)
    raise if run.call
    methods[fn.body.body.first.name.to_s] = impl
    raise unless run.call
  end
  puts [name,row[:origin][:witnesses].size].inspect
end
