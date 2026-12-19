require_relative "lower"
require "open3"

def compile(code)
  p = Prism.parse(code)
  raise unless p.success?
  Lower.new(Digest::SHA256.hexdigest(code)).expr(p.value.statements.body.first.body)
end

code = 'def f(input); /\A#{seen = input}\z/.source; end'
ir = compile(code)
out,status = Open3.capture2("lean","--run","PatternCheck.lean",stdin_data:JSON.generate(ir)+"\n")
abort out unless status.success?
actual = out.lines.map { |l| JSON.parse(l) }
expected = ["x",2,"\\d","["].map do |input|
  seen = nil
  result = begin
    source = /\A#{seen = input}\z/.source
    {"normal"=>{"v"=>{"str"=>{"s"=>source}}}}
  rescue RegexpError => ex
    {"raised"=>{"e"=>{"str"=>{"s"=>ex.class.name}}}}
  end
  [result,seen.is_a?(String) ? {"str"=>{"s"=>seen}} : {"num"=>{"i"=>seen}}]
end
raise actual.inspect unless actual == expected + expected.map { |_,s| ["unknown",s] }
%w[o i m x n].each do |flag|
  begin
    compile(code.sub("/.source","/#{flag}.source"))
    raise "accepted flag"
  rescue Lower::Unsupported
  end
end
puts "Regex sources 3, exception 1, missing compilation 4, unsupported flags 5"
