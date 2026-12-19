require_relative "concern_read"
dir = ARGV.fetch(0)
base = File.read("#{dir}/graph.rbs")
raise unless Digest::SHA256.hexdigest(base) == "d3f8a9ea6d6b7d8112f23bc8bceda83a80aa565e85a495b8347207d3b0718429"
rows = JSON.load_file("#{dir}/one.json")
expected = rows.flat_map do |f|
  n,t = f.fetch("name"),"::#{f.fetch('target')}"
  raise unless f.fetch("binding") == "Generated" && f.fetch("blocked").empty?
  {n=>"() -> #{t}?", "#{n}="=>"(#{t}?) -> #{t}?", "reload_#{n}"=>"() -> #{t}?",
   "build_#{n}"=>"() -> #{t}", "create_#{n}"=>"() -> #{t}", "create_#{n}!"=>"() -> #{t}",
   "reset_#{n}"=>"() -> nil"}.map { |m,s| ["::#{f.fetch('owner')}",m,:instance,[s]] }
end
shells = rows.map { |f| f.fetch("target") }.uniq.sort.map { |t| "class ::#{t}\nend\n" }.join
path = "#{dir}/singular.rbs"
File.write(path,base + shells + File.read("#{dir}/one.rbs"))
all = decode(File.read(path))
raise unless all == decode(base) + expected
dup = all.group_by { |row| row.take(3) }.select { |_,ms| ms.size > 1 }
raise dup.inspect unless dup.empty?
p all.size
prior = File.read("#{dir}/graph_tests.json")
raise unless Digest::SHA256.hexdigest(prior) == "9023c37e694d9ec08de72fc5df7fff447d9d8ca7973ea0aefe4ccf464c890dde"
cases = JSON.parse(prior).to_h
deps = {}
rows.each_with_index do |f,j|
  site = "#{f['owner']}##{f['name']}"
  cols = ["#{f['owner']}.id"] + f.values_at("key","discriminator").compact.map { |k| "#{f['target']}.#{k}" }
  7.times do |k|
    i = 1042 + j*7 + k
    deps[i] = ["binding:#{site}","singleCache","singleCache:#{site}","local:#{i}"] + cols.map { |c| "routeColumn:#{c}" }
  end
end
deps.values.flatten.uniq.each { |d| cases[[d]] ||= [] }
tests = cases.map { |cut,old| [cut,old + deps.filter_map { |i,ds| i unless (cut & ds).empty? }] }
p tests.size
File.write("#{dir}/single_tests.json",JSON.generate(tests))
parsed = all.drop(1042).map do |o,m,k,s|
  raise unless k == :instance && s.one?
  args,ret = s.first.split(" -> ",2)
  [o,[m,[args,ret]]]
end
File.write("#{dir}/single_parsed.json",JSON.generate(parsed))
