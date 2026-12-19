require "json"
require "digest"
require "tmpdir"
require "open3"
require "rbconfig"

Dir.mktmpdir do |dir|
  path = File.join(dir,"trial.tsv")
  manifest = File.join(dir,"hashes.json")
  source = "owner\tsingleton\tname\tslot\ttype\tplace\nBox\tfalse\tread\treturn\t::String\tbox.rbs:3\n"
  File.write(path,source)
  hash = Digest::SHA256.hexdigest(source)
  File.write(manifest,JSON.generate({"trial"=>hash}))
  parse = -> { Open3.capture3(RbConfig.ruby,File.join(__dir__,"table.rb"),dir,manifest) }
  result,err,ok = parse.call
  raise err unless ok.success?
  s = JSON.parse(result).fetch("trial").first
  raise unless s.values_at("tsv_line","stage_sha","singleton","file","line") == [2,hash,false,"box.rbs",3]
  File.write(path,source.sub("String","Integer"))
  raise if parse.call.last.success?
  bad = source.sub("false","unknown")
  File.write(path,bad)
  File.write(manifest,JSON.generate({"trial"=>Digest::SHA256.hexdigest(bad)}))
  raise if parse.call.last.success?
end
puts "Stage row identity, digest and side controls passed"
