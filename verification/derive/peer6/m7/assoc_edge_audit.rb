require "json"
require "digest"
dir = ARGV.fetch(0)
read = ->(name) { JSON.load_file("#{dir}/#{name}.json") }
report = read.call("assoc_edges")
keys = read.call("assoc_manifest").fetch("manifest").map { |m| m.fetch("member").take(2).join("#").delete_prefix("::") }
resolve = ->(name) { raise name unless keys.count(name) == 1; keys.index(name) }
tokens = []
check_range = lambda do |path,offset,text|
  raw = File.binread("verification/targets/lobsters/#{path}")
  raise text unless raw.byteslice(offset,text.bytesize) == text
end
report.fetch("evidence").each do |src,to,kind,path,offset,text|
  check_range.call(path,offset,text)
  tokens << {caller:resolve.call(src), callee:resolve.call(to), external:""}
end
report.fetch("missing").each do |src,text,recv,path,offset,name|
  check_range.call(path,offset,text)
  tokens << {caller:resolve.call(src),callee:nil,external:"external:#{recv || '?'}##{name}"}
end
report.fetch("supers").each do |src|
  tokens << {caller:resolve.call(src),callee:nil,external:"binding:#{src}"}
end
File.write("#{dir}/assoc_tokens.json",JSON.generate(tokens))
p tokens.size
