require_relative "lower"
require "open3"
require "tempfile"
gem "rack","3.2.9"
require "rack"

file,line = Rack::Builder.instance_method(:to_app).source_location
raise unless line == 270 && Rack.release == "3.2.9"
src = File.binread(file)
d = Prism.parse(src).value.breadth_first_search { |x| Prism::DefNode === x && x.name == :to_app && x.location.start_line == line }
tree = Lower.new(Digest::SHA256.hexdigest(src)).expr(d.body)
out,status = Open3.capture2("lean","--run","BuilderPath.lean",stdin_data:JSON.generate(tree)+"\n")
abort out unless status.success?
app = ->(_) { [200,{},[]] }
b = Rack::Builder.new
b.run(app)
raise unless b.to_app.equal?(app) && Rack::Builder.app { run app }.equal?(app)
raise if app.is_a?(Rack::URLMap)
script = "run ->(_) { [200,{},[]] }"
Tempfile.create(["builder",".ru"]) do |f|
  f.write(script)
  f.flush
  [Rack::Builder.new_from_string(script),Rack::Builder.load_file(f.path)].each do |v|
    raise unless Proc === v && !v.is_a?(Rack::URLMap)
  end
end
begin
  Rack::Builder.new.to_app
  abort "missing exception"
rescue RuntimeError => e
  raise unless e.message == "missing run or map statement"
end
expected = [[{"normal"=>{"v"=>{"obj"=>{"id"=>1}}}},true],
            [{"raised"=>{"e"=>{"str"=>{"s"=>"RuntimeError"}}}},true],
            ["unknown",true]]
raise out unless out.lines.map { |l| JSON.parse(l) } == expected
puts "Builder: four URLMap counterexamples, two modeled exits, one revoked permission"
