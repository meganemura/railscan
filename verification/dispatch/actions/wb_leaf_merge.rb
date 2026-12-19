require "rbs"
require "json"
require "digest"
require "fileutils"
root,full,base,out = ARGV
raise if File.exist?(out)
proof = JSON.parse(File.read(base+".json"))
raise unless proof["boot"] == Digest::SHA256.file(full+"/facts.json").hexdigest
proof.fetch("manifest").each { |f,id| raise f unless Digest::SHA256.file(root+"/"+f).hexdigest == id }
JSON.parse(File.read(full+"/facts.json")).dig("inputs","files").each do |f,id|
  next unless f.start_with?("app/") && f.end_with?(".rb")
  raise f unless Digest::SHA256.file(root+"/"+f).hexdigest == id
end
blocked = ENV.fetch("HOLD","").split
dict = "::Hash[::String | ::Symbol, ::String | ::Numeric | bool | nil | ::ActionDispatch::Http::UploadedFile]"
plans = {
 "pages_controller"=>[["default_leaf_params"," -> untyped\n"," -> { title: \"Untitled\" }\n",%w[page]]],
 "leafables_controller"=>[["default_leaf_params"," -> untyped\n"," -> { title: ::String }\n",%w[human declaration]],
    ["leaf_params"," -> untyped\n"," -> #{dict}\n",%w[page human merge]]],
 "leaf/editable"=>%w[edit update_and_record_edit update_without_recording_edit].map do |name|
   old,newtype = name=="edit" ? ["leaf_params: untyped","leaf_params: #{dict}"] : ["untyped leaf_params","#{dict} leaf_params"]
   [name,old,newtype,%w[page human merge closed]+[name]]
 end
}
ledger = []
FileUtils.cp_r(base,out)
plans.each do |stem,changes|
  src = File.read(base+"/"+stem+".rbs")
  digest = Digest::SHA256.hexdigest(src)
  changes.each do |name,old,newtype,deps|
    rows = src.lines.select { _1.match?(/^  (private )?def #{name}: /) }
    raise name unless rows.one? && rows.first.include?(old)
    missing = blocked & deps
    ledger << [stem,digest,name,newtype,deps,missing]
    next unless missing.empty?
    src.sub!(rows.first,rows.first.sub(old,newtype))
  end
  RBS::Parser.parse_signature(src)
  File.write(out+"/"+stem+".rbs",src)
end
proof["merge"] = ledger
proof["assumes"] += ["model_name.human returns String with ordinary translations",
 "plain Hash#merge of symbol title and permitted string key; normal JSON/form scalars and uploads only",
 "no custom request objects or exotic scalar types, no new writers, three controller family only"]
File.write(out+".json",JSON.pretty_generate(proof))
