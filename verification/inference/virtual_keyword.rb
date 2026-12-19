# frozen_string_literal: true
require_relative "branch_slot_transport"
require_relative "guard_map_read"
require_relative "keyword_default"

app,dir,ledger,aligned,path,rel,selector,keyword,facts,controller,out = ARGV
data = JSON.parse(File.read(ledger))
raise unless Digest::SHA256.file(facts).hexdigest == data["boot"]
texts = data.fetch("sources").to_h do |file,sha|
  src = File.read(File.join(app,file))
  raise file unless Digest::SHA256.hexdigest(src)==sha
  [file,src]
end
rows = KeywordDefault.gather(texts,controller,selector,keyword) or raise "open"
mod = Prism.parse(texts.fetch(path)).value.statements.body.first
owner = mod.constant_path.slice
fn = mod.body.body.grep(Prism::DefNode).find { _1.name.to_s==selector }
opt = fn.parameters.keywords.find { _1.name.to_s==keyword }
raise unless Prism::OptionalKeywordParameterNode === opt && Prism::HashNode === opt.value && opt.value.elements.empty?
base = Prism.parse(texts.fetch(controller)).value.statements.body.first
abstract = base.body.body.grep(Prism::DefNode).find { _1.name.to_s == keyword }
raise unless abstract.body.slice.start_with?("raise NotImplementedError.new ") && abstract.body.body.one?
spaces = JSON.parse(File.read(facts))["namespaces"]
hosts = spaces.select { _1["superclass"]==base.constant_path.slice }.map { _1["name"] }
raise if hosts.empty? || spaces.any? { hosts.include?(_1["superclass"]) }
contracts = AlignedExit.contracts(dir)
edges = hosts.map do |host|
  key = [host,"instance",keyword]
  c = contracts.fetch(key)
  raise unless c[:types]==["::ActionController::Parameters"] && data["evidence"].any? { _1["key"] == key }
  {dispatch:key,contract:c}
end
paired = JSON.parse(File.read(aligned)).select { _1["path"]==path }
raise unless paired.one? && paired.first["sha"]==data["sources"][path]
_,arms = BranchSlotTransport.derive(texts.fetch(path),selector,keyword,paired.first["pairs"],allow_guard:true)
raise unless arms
guard = GuardMapRead.inspect_path(texts.fetch(path),selector,keyword,paired.first["pairs"]) or raise "guard"
type = "(::ActionController::Parameters | ::Hash[::Symbol, ::String])"
sig = File.read(File.join(dir,rel))
source = [owner,"instance",selector]
([[selector,keyword,nil,nil]]+arms).each do |name,param,index,site|
  entry = data["evidence"].find { _1["key"]==[owner,"instance",name] }
  old = entry.fetch("after")
  raise unless sig.lines.map(&:chomp).count(old)==1
  if site
    raise unless old.start_with?("  private def ") && texts.values.sum { _1.scan(/\b#{Regexp.escape(name)}\b/).size }==2
    fresh = old.sub(/untyped #{Regexp.escape(param)}(?=[,)])/,"#{type} #{param}")
    deps = [{dispatch:source,index:,site:}]
  else
    fresh = old.sub("?#{keyword}: untyped","?#{keyword}: #{type}")
    deps = edges
  end
  raise if fresh == old
  entry["after"] = fresh
  entry["origin"]["virtual_input"] = {deps:,rows:,controller:,keyword:,guard:,assumes:"closed ordinary dispatch, no further subclasses, no external or reflective calls, guard does not mutate input or aliases. Withdraw on any new caller, body or dispatch."}
  sig = sig.sub(old,fresh)
  puts fresh
end
raise if File.exist?(out)
FileUtils.mkdir_p(File.dirname(File.join(out,rel)))
File.write(File.join(out,rel),sig)
File.write(out+".json",JSON.generate(data))
