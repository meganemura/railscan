require "json"
require "parser/ruby34"
data=JSON.parse(File.read(ARGV.fetch(0)))
cases=["1 + 2","x = -4; x.foo(3)","class A; def x(y); return y + 1; end; end",
 "BEGIN { 1 }","a, b = [1, 2]","if x; !y; else; z; end","alias foo bar",
 "begin; x; rescue; y; end","{a: 1}","foo { |x| x * 2 }"]
observed=[]
data["results"].each do |group|
  name=group.fetch("name")
  require "parser/#{name.downcase}"
  host=Parser.const_get(name)
  keys=group["found"].select{|r|r["active"]}.map{|r|r["key"].last.to_sym}
  tp=TracePoint.new(:return) do |e|
    next unless e.defined_class==host && keys.include?(e.method_id)
    observed<<[name,e.method_id,e.return_value.class.name]
  end
  cases.each do |src|
    parser=host.new
    buffer=Parser::Source::Buffer.new("(input)")
    buffer.source=src
    # Count only completed parses. TracePoint return can also fire on unwinding.
    prior=observed.size
    begin
      node=tp.enable{parser.parse(buffer)}
      observed.slice!(prior..) unless node
    rescue Parser::SyntaxError
      observed.slice!(prior..)
    end
  end
end
File.write(ARGV.fetch(1),JSON.generate(observed))
p [observed.size,observed.uniq.size,observed.map(&:last).tally]
