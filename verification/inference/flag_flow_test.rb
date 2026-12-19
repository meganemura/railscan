# frozen_string_literal: true
require_relative "flag_flow"
src = <<~SOURCE
  def apply
    problem = if !(item = lookup)
      "missing"
    elsif item.hidden?
      "hidden"
    end
    if problem
      notify(problem)
      return
    end
    store(item)
    log(item.id)
  end
SOURCE
derive = lambda do |text,type="::Item?"|
  parsed = Prism.parse(text)
  raise unless parsed.success?
  FlagFlow.derive(parsed.value.statements.body.first,source:text.index("lookup"),result:type,target:["::Index",false,"lookup"])
end
proof = derive.call(src)
raise unless proof[:uses].size == 2 && proof[:after] == "::Item" && proof[:result] == "::Item?"
raise if derive.call(src,"untyped")
['false','nil'].each { raise if derive.call(src.sub('"missing"',_1)) }
raise if derive.call(src.sub("return","nil"))
raise if derive.call(src.sub("store(item)","item = nil; store(item)"))
raise if derive.call(src.sub("if problem","if !problem"))
raise if derive.call(src.sub("store(item)","[1].each { |item| store(item) }"))
puts proof.inspect
captured = src.sub("log(item.id)","respond { log(item.id) }")
raise unless derive.call(captured)[:uses].size == 2
raise if derive.call(captured.sub("log(item.id)","item = nil; log(item.id)"))
klass = Class.new do
  attr_accessor :value,:events
  def lookup = value
  def store(item) = events << item
  def log(id) = events << id
  def notify(problem) = events << problem
  def respond = yield
end
klass.class_eval(captured)
obj = klass.new
item = Struct.new(:id,:hidden?)
ok = item.new(7,false)
[[nil,["missing"]],[item.new(8,true),["hidden"]],[ok,[ok,7]]].each do |value,expected|
  obj.value,obj.events = value,[]
  obj.apply
  raise unless obj.events == expected
end
