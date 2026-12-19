require_relative "gem_sites"
require "tmpdir"

def rejected(root,rows,reason)
  GemSites.check(root,rows)
  raise "unexpected acceptance"
rescue RuntimeError => e
  raise unless e.message == reason
end

root = Gem::Specification.find_by_name("rack","3.2.9").full_gem_path
example = {"lemma"=>"control","file"=>"lib/rack/request.rb",
  "sha256"=>"9241af9b98246fea255b2be54b31a0c8efa5d2a28b26e57dc1c85ba1c9e79658",
  "owner"=>"Rack::Request::Helpers","line"=>596,"singleton"=>false,"name"=>"base_url","type"=>"::String"}
result = GemSites.check(root,[example])
raise unless result[:definitions].first[:witness] && result[:application_counts].nil?
puts JSON.generate(result)
{"line"=>597,"owner"=>"Other","singleton"=>true,"name"=>"other"}.each do |k,v|
  rejected(root,[example.merge(k=>v)],"ambiguous or missing definition")
end
rejected(root,[example.merge("sha256"=>"0"*64)],"stale source")
rejected(root,[example.merge("type"=>"untyped")],"untyped")
rejected(root,[example,example],"duplicate lemma")
rejected(root,[example,example.merge("lemma"=>"duplicate")],"duplicate site")
event = {"event"=>"test","rule"=>"test-rule"}
rejected(root,[example.merge("applications"=>[event,event])],"duplicate event")
Dir.mktmpdir do |dir|
  src = "class Sample\n  def f; @a; end\n  def g; yield; end\nend\n"
  File.write("#{dir}/test.rb",src)
  row = example.merge("file"=>"test.rb","owner"=>"Sample","sha256"=>Digest::SHA256.hexdigest(src))
  result = GemSites.check(dir,[row.merge("name"=>"f","line"=>2,"applications"=>[event,event.merge("event"=>"test2")]),
                             row.merge("lemma"=>"second","name"=>"g","line"=>3)])
  raise unless result[:application_counts] == {"test-rule"=>2} && result[:traced_definitions] == 1 &&
    result[:definitions].map { |x| x[:witness] } == [true,false]
end
puts "Nine rejected inputs, synthetic events counted separately from sites"
