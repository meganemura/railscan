# frozen_string_literal: true
require_relative "grouped_keys"

def observe(flags)
  groups = {}
  groups["a"] = [1] if flags.shift
  flags.shift ? groups["a"].size : 1
end
raise unless observe([true,true]) == 1 && observe([false,false]) == 1 && observe([true,false]) == 1
begin
  observe([false,true])
  raise
rescue NoMethodError => e
  raise unless e.name == :size && e.receiver.nil?
end
raise unless ARGV.size == 2
ARGV.each do |file|
  a,b = File.readlines(file).grep(/^\{/).map { JSON.parse(_1) }
  before,after = a["before"],b["after"]
  raise unless before["diagnostics"] == after["diagnostics"] && [before,after].all? { _1["failed"].empty? }
  src = a["source"]
  derive = lambda do |text|
    fn = Prism.parse(text).value.statements.body.last.body.body.first
    GroupedKeys.derive(fn,"Order",a["model"],before["calls"].map { _1.transform_keys(&:to_sym) },a["boot"],normal_only:true)
  end
  raise unless derive.call(src).fetch(:normal_only)
  plain = src.sub("(groups[key].size rescue nil)","groups[key].size").sub("groups[key]&.size","groups[key].size")
  normal = derive.call(plain)
  raise unless normal.values_at(:outcome,:result) == [:exception,"::Array[::Integer]"]
  {"groups[key]&.size"=>:safe_nil,"(groups[key].size rescue nil)"=>:rescued_nil}.each do |access,reason|
    nullable = derive.call(plain.sub("groups[key].size") { access })
    raise unless nullable.values_at(:outcome,:result) == [reason,"::Array[::Integer?]"]
  end
  raise if derive.call(plain.sub("groups[key].size","(groups[key].size rescue :unknown)"))
  expected = src == plain ? "::Array[::Integer]" : "::Array[::Integer?]"
  raise unless b["fact"]["result"] == expected
  raise if derive.call(src.sub("groups = {}","groups = external"))
  raise if derive.call(src.sub("if details.enabled?","if mutate(groups)"))
  x,y = [before,after].map { |s| s["results"].map { _1.values_at("line","name","body") } }
  raise unless y-x == [[50,"grouped",src == plain ? expected : "::Array[(::Integer | nil)]"],[66,"first_group","(::Integer | nil)"]]
  p y-x
end
