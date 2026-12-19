require_relative "bounded_exit"
require "uri"
def infer(src)
  t = Prism.parse(src)
  raise unless t.success?
  f = t.value.statements.body.first
  queue = [f]
  index = {}
  queue.each do |n|
    queue.concat(n.compact_child_nodes)
    next unless Prism::CallNode === n
    index[[n.location.start_offset,n.location.end_offset,n.name.to_s]] =
      {parse:["::URI.parse","::URI::Generic"],host:["::URI::Generic#host","(::String | nil)"],hexdigest:["::Digest::Class.hexdigest","::String"]}[n.name]
  end
  BoundedExit.infer(f,index)
end
src = "def f(x); u=URI.parse(x); if ok; u.host; else; x; end; end"
raise unless infer(src)[:bound]=="::_ToStr"
raise if infer(src.sub("if ok","if x = 123"))
raise if infer(src.sub("u.host","u&.host"))
raise if infer(src.sub("else; x","else; other"))
raise unless infer('def f; Digest::SHA256.hexdigest "#{value}"; end')[:result]=="::String"
raise if infer('def f; Digest::SHA256.hexdigest "#{return nil}"; end')
obj = Struct.new(:to_str).new("other:opaque")
raise unless URI.parse(obj).host.nil?
puts "bounded exit tests OK"
