# Static research only. The resolver is a conditional profile, not a checker.
require "steep"
require_relative "exits"
require "digest/sha1"
source = File.binread(ENV.fetch("ARMS"))
raise "unexpected peer source" unless Digest::SHA1.hexdigest("blob #{source.bytesize}\0#{source}") == "8a7b8e414bdacb39db2bdc359a6cb0313fb545d7"
require File.expand_path(ENV.fetch("ARMS"))

require_relative "selection"

def peer(definition,back)
  api = Sigfactory::FormatArms
  calls = {}
  walk = lambda do |node|
    next unless Parser::AST::Node === node
    if node.type == :send && !node.children.first
      sym = node.children[1]
      t = Exits::API[sym] || (back && Exits::BACK.include?(sym) ? "::Integer" : "untyped")
      calls[api.place(node)] = [t,sym == :respond_to ? [api::MIME_RESPONDS] : []]
    end
    node.children.each { walk.call(_1) }
  end
  walk.call(definition)
  api.type(definition.children.last,->(place){calls[place]})&.delete("()")&.split(" | ")&.sort
end

require_relative "query"
class LinkedSelection < Selection
  prepend ScalarQuery
end

root,out = ARGV
rows = File.readlines("#{out}/formats.jsonl").map { JSON.parse(_1) }
JSON.parse(File.read("#{out}/nested.json")).each do |r|
  path,sha,byte = r.fetch("site")
  rows << {"path"=>path,"sha"=>sha,"byte"=>byte,"name"=>r["name"],"nested"=>true}
end
report = JSON.parse(File.read("#{out}/report.json")).fetch("rows")
joined = rows.map do |r|
  path,sha,byte = r.fetch_values("path","sha","byte")
  src = File.read(File.join(root,path))
  raise unless Digest::SHA256.hexdigest(src) == sha
  refs = report.select { _1.values_at("path","sha","byte") == [path,sha,byte] }
  raise unless refs.one? && refs.first["name"] == r["name"]
  node = Prism.parse(src).value.breadth_first_search { Prism::DefNode === _1 && _1.name_loc.start_offset == byte }
  raw = Steep::Source.new_parser.parse(Parser::Source::Buffer.new(path,1,source:node.slice))
  raise unless raw.type == :def && raw.children.first == node.name
  prior,back = [false,true].map { peer(raw,_1) }
  plan = Selection.new.result(node)
  residual = r["residual"] || []
  final = plan[:type]
  combined = prior && !r["nested"] ? (prior | residual).sort : nil
  json_only = Selection.new(selected: :json).result(node) unless final
  linked = LinkedSelection.new.result(node)
  profile = linked[:type]
  scoped = "def #{node.name}: () ?{ (?) -> untyped } -> (#{profile})" if profile
  RBS::Parser.parse_signature("class Example\n  #{scoped}\nend\n") if scoped
  controls = {renderer:[:render],redirect_back:Exits::BACK,selection:[:respond_to],redirect:[:redirect_to,*Exits::BACK]}
  withdrawn = controls.transform_values { Selection.new(off:_1).result(node)[:type] }
  decl = "def #{node.name}: () ?{ (?) -> untyped } -> (#{final})" if final
  RBS::Parser.parse_signature("class Example\n  #{decl}\nend\n") if decl
  {path:,sha:,byte:,owner:refs.first.fetch("owner"),name:node.name,prior:,back:,residual:,combined:,
    nested:!!r["nested"],result:final,json_only:,decl:,plan:,profile:,scoped:,linked:,withdrawn:,accepted:false}
end
raise unless joined.map { _1.values_at(:path,:sha,:byte) }.uniq.size == joined.size
p [joined.size,joined.count { _1[:prior] },joined.count { _1[:back] },joined.count { _1[:result] }]
p joined.map { _1[:profile] }.tally
p joined.map { _1[:result] }.tally
p joined.first[:withdrawn].keys.to_h { |k| [k,joined.count { _1[:withdrawn][k] }] }
joined.each do |r|
  p r.values_at(:owner,:name,:prior,:residual,:result) if !r[:prior] || r[:residual].any? || r[:nested]
end
File.write("#{out}/joined.json",JSON.pretty_generate(joined))
base = JSON.parse(File.read("#{out}/members.json"))
keys = base.map { _1.values_at("path","sha","byte") }
raise unless keys.uniq == keys
joined.each do |r|
  raise if keys.include?(r.values_at(:path,:sha,:byte))
  raise if r[:result] && r[:result] != r[:profile]
  raise if r[:combined] && r[:combined] != r[:result].split(" | ")
end
contract = {
  accepted:false, denominator:report.size, before:base.size,
  open:base.size + joined.count { _1[:result] },
  scalar:base.size + joined.count { _1[:profile] },
  assumptions:JSON.parse(File.read("#{out}/report.json")).fetch("assumptions") + [
    "synchronous respond_to executes exactly one registered arm or raises; implicit arm yields nil",
    "no alternative collector registrations or block control transfers outside the model"],
  profile:"stable params key, absent or plain String only; not guaranteed by public route",
  json_only:"only on held sites assuming exact json arm selected, no fallback",
  invalidate:%w[report.json members.json formats.jsonl nested.json joined.json].to_h { |f| [f,Digest::SHA256.file("#{out}/#{f}").hexdigest] }
}
p contract.slice(:denominator,:before,:open,:scalar)
File.write("#{out}/contract.json",JSON.pretty_generate(contract))
