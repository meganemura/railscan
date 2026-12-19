require "json"
require "digest"
require "fileutils"
require "rbs"
base,out = ARGV
raise if File.exist?(out)
proof = JSON.parse(File.read(base+".json"))
raise unless proof["boot"] == "b54a88c7de84149beb1087a8c0f31ea1e5f32fbe6ec2c4aba025f780e4a23f0b"
hold = ENV.fetch("HOLD","").split
FileUtils.cp_r(base,out)
inputs = {}
read = lambda do |stem|
  src = File.read(base+"/"+stem+".rbs")
  inputs[stem] = Digest::SHA256.hexdigest(src)
  src
end
write = lambda do |stem,src|
  RBS::Parser.parse_signature(src)
  File.write(out+"/"+stem+".rbs",src)
end
src = read.call("leaf/editable")
matcher = src.lines.grep(/^  def edit: /).fetch(0).match(/leafable_params: (.+), \?leaf_params: (.+)\) \?\{/)
content,attrs = matcher.captures
raise unless content.include?("::ActionController::Parameters") && attrs.start_with?("::Hash[")
leaf = !hold.include?("leaf")
owners = %w[page picture section]
child = (owners & hold).empty?
result = ENV["NO_ROLLBACK"] ? "true" : "true?"
contracts = {}
(["leaf"]+owners).each do |stem|
  next unless stem=="leaf" ? leaf : child
  rows = read.call(stem).lines
  idx = rows.index { _1.start_with?("  def update!: ") } or raise
  raise unless rows[idx+2].strip == "| (::Hash[::String, untyped] attributes) -> true"
  broad = attrs.sub("::String | ::Numeric","::Page | ::Section | ::Picture | ::String | ::Numeric")
  types = stem=="leaf" ? [attrs,broad] : [content]
  contracts[stem] = types
  rows.insert(idx+3,*types.map { "             | (#{_1} attributes) -> #{result}\n" })
  write.call(stem,rows.join)
end
if leaf
  raise unless src.scan("untyped leaf_params").size==2
  src.gsub!("untyped leaf_params",attrs+" leaf_params")
end
if child
  src.sub!("untyped leafable_params",content+" leafable_params") or raise
end
write.call("leaf/editable",src)
proof["update_contract"] = {inputs:,contracts:,hold:,result:,leaf:,child:,
  assumes:["same argument origins as input evidence; normal AR update! with permitted assignable keys",
    "no custom persistence overrides; no proof of commit even when returning true"],
  limit:"research-only additive signatures; prior true overloads still need independent rollback audit"}
File.write(out+".json",JSON.pretty_generate(proof))
