require_relative "concern_read"
dir = ARGV.fetch(0)
base = File.read("#{dir}/assoc_chain0.rbs")
raise unless Digest::SHA256.hexdigest(base) == "fa80127711f5c59d743fff2ba6e895c51712f479a380e2a4956be4d017ee3258"
facts = JSON.load_file("#{dir}/many.json")
raise unless facts.size == 39 && JSON.load_file("#{dir}/many_skips.json").size == 26
shells = "module ::ActiveRecord::Associations\nend\nclass ::ActiveRecord::Associations::CollectionProxy\nend\n"
[true,false].repeated_permutation(2) do |ids,records|
  expected = facts.flat_map do |f|
    t = "::Array[::#{f.fetch('target')}]"
    types = ["() -> ::ActiveRecord::Associations::CollectionProxy",
             records && "(#{t}) -> #{t}?", ids && "() -> ::Array[::Integer?]",
             records && "(::Array[::Integer]) -> #{t}?"]
    f.fetch("names").zip(types).filter_map do |name,ty|
      ["::#{f.fetch('owner')}",name,:instance,[ty]] if ty
    end
  end
  file = "#{dir}/collections-#{ids}-#{records}.rbs"
  File.write(file,base + shells + File.read("#{dir}/many-#{ids}-#{records}.rbs"))
  rows = decode(File.read(file))
  raise unless rows == decode(base) + expected
  dup = rows.group_by { |r| r.take(3) }.select { |_,g| g.size > 1 }
  raise dup.inspect unless dup.empty?
  p [ids,records,rows.size]
end
proxies = JSON.load_file("#{dir}/many_proxy.json")
raise unless proxies.size == 26
extra = proxies.map do |f|
  ["::#{f.fetch('owner')}",f.fetch("name"),:instance,["() -> ::ActiveRecord::Associations::CollectionProxy"]]
end
selected = File.read("#{dir}/collections-true-true.rbs")
path = "#{dir}/collections.rbs"
File.write(path,selected + File.read("#{dir}/many_proxy.rbs"))
all = decode(File.read(path))
raise unless all == decode(selected) + extra && all.map { |row| row.take(3) }.uniq.size == all.size
p all.size
