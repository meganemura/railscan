require "json"
require "open3"
require "digest"
root = ARGV.fetch(0)
raise unless Gem::Specification.find_by_name("scarp").version.to_s == "0.3.2"
raw = File.read("#{root}/compare.json")
raise unless Digest::SHA256.hexdigest(raw) == "f1ef56f570a86a19254d9bc6176bf240a7f04c1016fd67f5e8b8e6009bd6befa"
tests,results = JSON.parse(raw)
table = results.to_h do |mode,(_,diags)|
  path = "#{root}/#{mode}"
  raise unless File.readlines("#{path}/case.rb",chomp:true).drop(2) == tests
  log,ok = Open3.capture2("scarp","check","--jobs=1","--format=json","--calls",chdir:path)
  raise unless ok.exitstatus == 1
  f = JSON.parse(log).fetch("files").find { |x| x["path"] == "case.rb" }
  raise unless f.fetch("unchecked").empty? && f.fetch("status") == "typed"
  calls = f.fetch("calls").select { |c| c["receiver_type"] == "::Sample" }.sort_by { |c| c["start"]["line"] }
  raise unless calls.size == tests.size
  calls.each_with_index do |c,i|
    raise unless c.dig("start","line") == i+3 && tests[i].start_with?("s.#{c.fetch('method_name')}(")
  end
  p [mode,calls.map { |x| x.fetch("kind") }.tally]
  [mode,calls]
end
base = table.fetch("old")
table.each do |mode,rows|
  diff = rows.zip(base).flat_map { |x,y| (x.keys|y.keys).select { |k| x[k]!=y[k] } }
  p [mode,diff.tally]
end
raise unless table.fetch("split") == base
File.write("#{root}/sends.json",JSON.generate(table))
