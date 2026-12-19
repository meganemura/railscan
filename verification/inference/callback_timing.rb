require "sigfactory"
require "scarp"
require "tmpdir"
entries = {}
writes = (1..3).to_a.product(%w[a b],%w[a b],%w[a b],%w[a b],(1..3).to_a,[true,false]).map do |size,source,dest,guard,bind,n,early|
  edit = "b = #{bind}"
  push = "#{dest} << other if #{guard}.length == #{n}"
  body = early ? "#{edit}; #{push}" : "#{push}; #{edit}"
  "a=[#{Array.new(size,'Ticket.new').join(',')}]; b=[Ticket.new]; #{source}.each { |x| #{body} }"
end
reads=["a.each { |x| consume(x) }","b.each { |x| consume(x) }"]
writes.product(reads).each_with_index { |(write,read),i| entries[:"probe_#{i}"] = "a = [Ticket.new]; #{write}; #{read}" }
entries = entries.flat_map do |name, code|
  [:before,:after].map do |time|
    bind = code[/b = [ab]/]
    raise unless bind
    ["#{name}_#{time}", code.sub("b=[Ticket.new]; ", "b=[Ticket.new]; register_roots; ").sub(bind,time == :before ? "deliver; #{bind}" : "#{bind}; deliver")]
  end
end.to_h
Dir.mktmpdir do |dir|
  File.write("#{dir}/Steepfile", "target :app do\n check 'a.rb'\n signature 'a.rbs'\nend\n")
  source = "class Ticket; end\nclass Relay\n"+entries.map { |key,body| "def #{key}(other); #{body}; end" }.join("\n")+"\nend\n"
  File.write("#{dir}/a.rb",source)
  File.write("#{dir}/a.rbs","class Ticket\nend\nclass Relay\n def consume: (untyped) -> untyped\n"+entries.keys.map{|key| " def #{key}: (untyped) -> untyped"}.join("\n")+"\nend\n")
  [Sigfactory::ScarpProject,Sigfactory::Project].each do |checker|
    reader = checker.new(dir)
    calls = reader.calls(["a.rb"]).select { _1.name == "consume" }.sort_by(&:line)
    raise unless calls.size == entries.size
    p [checker,calls.length,calls.map { _1.arguments.first.last }.tally]
    raise unless calls.all? { _1.arguments.first.last == "untyped" }
  end
end
