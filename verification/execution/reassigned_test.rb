require_relative "lower"
require_relative "reassigned_scan"
require_relative "../../lib/sigfactory/results"
require "set"
require "open3"
require "tmpdir"
gem "nokogiri","1.19.5"
gem "mail","2.9.1"
gem "rack","3.2.9"
gem "net-imap","0.6.8"
require "nokogiri"
require "mail"
require "rack/multipart/parser"
require "net/imap"
imap = Net::IMAP.allocate
response = Net::IMAP::TaggedResponse.new("A1","OK",nil,nil)
condition = Object.new
condition.define_singleton_method(:wait) { |_| nil }
imap.define_singleton_method(:synchronize) { |&b| b.call }
imap.define_singleton_method(:new_cond) { condition }
imap.define_singleton_method(:generate_tag) { "A1" }
imap.define_singleton_method(:idle_response_timeout) { 0 }
imap.define_singleton_method(:get_tagged_response) { |*| response }
%i[put_string finish_sending_command add_response_handler remove_response_handler].each do |method|
  imap.define_singleton_method(method) { |*| nil }
end
raise unless imap.idle(0) {}.equal?(response)

native = File.read(File.join(Gem.loaded_specs.fetch("nokogiri").full_gem_path,"ext/nokogiri/gumbo.c"))
raise unless native.include?('rb_iv_set(rdoc, "@url", args->url_or_frag)') &&
             native.include?('rb_iv_set(rdoc, "@quirks_mode", INT2NUM(')
url = "https://example.org/"
docs = [Nokogiri::HTML5::Document.new,Nokogiri::HTML5.parse("hello",url),Nokogiri::HTML5.parse("<!DOCTYPE html>")]
raise unless docs.map { |d| [d.quirks_mode,d.url] } == [[nil,nil],[1,url],[0,nil]]
enc = Mail::Encodings::TransferEncoding
seven = Mail::Encodings::SevenBit
raise unless enc.lowest_cost("a",[]).nil? && enc.lowest_cost("a",[seven]) == seven
raise unless enc.renegotiate(seven,seven,"a",[seven]) == seven
doc = Nokogiri::XML("<r/>")
raise unless doc.send(:related_class,"Node") == Nokogiri::XML::Node && doc.send(:related_class,"Missing").nil?
parser = Rack::Multipart::Parser
raise unless parser.send(:parse_boundary,"text/plain").nil? &&
             parser.send(:parse_boundary,"multipart/form-data; boundary=abc") == "abc"
puts "Readers 6, selection 3, class lookup 2, boundary 2, controlled idle 1"

# Supply the disputed inputs to the local consumer, not a reconstruction
# of the upstream checker or a claim about another revision's outputs.
r = Sigfactory::Results
m = r::Method.new("Sample","f",false,false,false,[],nil)
v = r::Variable.new("Sample","@f","nil",nil)
raise unless r.verdict(m,[],Set.new,readers:{["Sample","f"]=>"@f"},variables:{["Sample","@f"]=>v}) == ["nil",nil]
found = r::Result.new(path:"probe.rb",line:1,owner:"Sample",name:"f",singleton:false,body:"nil",body_text:"x",returns:[])
raise unless r.verdict(m,[found],Set.new) == ["nil",nil]
puts "Both synthetic nil inputs retained"

cases = ["xs.each { |v| x = v }","xs.each { |x| x = 7 }",
         "xs.each { |v| next if v; x = v }","xs.each { |v| x = v; break }",
         "xs.each { |v| begin; next; ensure; x = v; end }"]
rows = []
expected = []
cases.each do |expr|
  code = "def f(xs); x = nil; #{expr}; x; end"
  obj = Object.new
  obj.singleton_class.class_eval(code)
  tree = Prism.parse(code)
  raise unless tree.success?
  lower = Lower.new(Digest::SHA256.hexdigest(code))
  ir = lower.expr(tree.value.statements.body.first.body)
  sample_key = expr == cases.first ? lower.sites.fetch(0) : ""
  [[],[0],[1,2]].each do |values|
    rows << JSON.generate(tree:ir,values:values,sampleKey:sample_key)
    got = obj.f(values)
    value = got.nil? ? "null" : {"num"=>{"i"=>got}}
    expected << [{"normal"=>{"v"=>value}},value]
  end
end
out,status = Open3.capture2("lean","--run","ReassignedCheck.lean",stdin_data:rows.join("\n")+"\n")
abort out unless status.success?
actual = out.lines.map { |l| JSON.parse(l) }
raise actual.zip(expected).reject { |a,b| a == b }.inspect unless actual == expected
puts "MRI vs Lean #{actual.size}, non-nil #{expected.count { |_,v| v != "null" }}"

Dir.mktmpdir do |dir|
  Dir.mkdir("#{dir}/sig")
  File.write("#{dir}/Steepfile", <<~RUBY)
    target :lib do
      signature "sig"
      check "probe.rb"
    end
  RUBY
  File.write("#{dir}/sig/test.rbs", <<~RBS)
    class Sample
      def captured: (Array[Integer]) -> String
      def shadow: (Array[Integer]) -> String
    end
  RBS
  File.write("#{dir}/probe.rb", <<~RUBY)
    class Sample
      def captured(xs)
        x = nil
        xs.each { |v| x = v }
        x
      end
      def shadow(xs)
        x = nil
        xs.each { |x| x = 7 }
        x
      end
    end
  RUBY
  out,status = Open3.capture2e("steep","check","-j","1",chdir:dir)
  raise out unless status.exitstatus == 1 && out.scan(/body have type `nil`/).size == 2 && out.scan(/Diagnostic ID:/).size == 2
  file = "#{dir}/sig/test.rbs"
  File.write(file,File.read(file).gsub("-> String","-> nil"))
  out,status = Open3.capture2e("steep","check","-j","1",chdir:dir)
  raise out unless status.success? && out.include?("No type error")
  puts "Two intentional nil body diagnostics, zero diagnostics with nil signatures"
end

{enc.method(:lowest_cost)=>[:best],enc.method(:renegotiate)=>[],
 Nokogiri::ClassResolver.instance_method(:related_class)=>[:klass],
 Net::IMAP.instance_method(:idle)=>[:response],
 parser.method(:parse_boundary)=>[:boundary]}.each do |meth,keys|
  file,line = meth.source_location
  source = Prism.parse_file(file)
  raise unless source.success?
  found = []
  Inventory.walk(source.value) do |d,*|
    found << ReassignedScan.keys(d.body) if d.location.start_line == line && d.name == meth.name
  end
  raise [meth.name,found].inspect unless found == [keys]
end
cases.first(2).zip([[:x],[]]).each do |expr,keys|
  d = Prism.parse("def f(xs); x = nil; #{expr}; x; end").value.statements.body.first
  raise unless ReassignedScan.keys(d.body) == keys
end
puts "Four direct exposures, one indirect caller and two scope controls"

# The second block shadows x. The other four capture it, including the
# skipped and ensure paths. Simulate both untyped and incompatible checks.
requests = []
answers = []
expected.each_with_index do |(_,local),i|
  shadow = i / 3 == 1
  raise if shadow && local != "null"
  [{typed:false,subtype:true},{typed:true,subtype:false}].each do |check|
    requests << JSON.generate(initialized:true,firstTyped:true,complete:true,
                              clean:true,sites:shadow ? [] : [check])
    answers << shadow
  end
end
out,status = Open3.capture2("lean","--run","ReachCheck.lean",stdin_data:requests.join("\n")+"\n")
abort out unless status.success?
raise unless out.lines.map { |l| JSON.parse(l) } == answers
puts "P-REACH 24 refusals, 6 shadow controls"
