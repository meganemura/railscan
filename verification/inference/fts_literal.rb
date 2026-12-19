# frozen_string_literal: true
require_relative "fts_pick"

root,ledger,aligned,helper,model,out,app = ARGV
data = JSON.parse(File.read(ledger))
entries = data.fetch("evidence").select do |e|
  o = e["origin"]
  o.is_a?(Hash) && o["sql"] && o["conditional_input"]=="::String" && e["key"].last==o["callee"]
end
raise unless entries.one?
entry = entries.first
origin = entry.fetch("origin")
path = origin.fetch("path")
records = JSON.parse(File.read(aligned)).select { _1["path"]==path }
raise unless records.one? && records.first["sha"]==data["sources"].fetch(path)
sites = records.first.fetch("pairs")
outer = sites.select { |k,_,_| k.last=="pick" && k[1]<origin.fetch("site") }
raise unless outer.one?
span,x,y = outer.first
raise unless [x,y].all? { _1["kind"]=="typed" && _1["method_decls"]&.one? && _1["method_decls"]==x["method_decls"] }
owner = x["method_decls"].first.delete_suffix("#pick")
inner = sites.select { |k,_,_| k.last=="sql" && k[0]>span[0] && k[1]<span[1] }
raise unless inner.one? && inner.first.drop(1).all? { _1["method_decls"]==["::Arel.sql"] && _1["kind"]=="typed" }
expr = origin.fetch("sql").first
raise unless expr.match?(/\Ahighlight\(\w+,\s*\d+,\s*'[^'"]*',\s*'[^'"]*'\)\z/i)
src = File.read(File.join(app,path))
schema = File.read(File.join(app,"db/schema.rb"))
raise unless Digest::SHA256.hexdigest(src)==records.first["sha"] &&
  Digest::SHA256.hexdigest(schema)==origin.fetch("schema") &&
  Digest::SHA256.file(File.join(app,"config/database.yml")).hexdigest==origin.fetch("adapter")
tree = Prism.parse(src)
raise unless tree.success?
fns = FtsPick.nodes(tree.value).grep(Prism::DefNode)
callers = fns.select { _1.name.to_s==origin["caller"] }
raise unless callers.one?
site,sql = FtsPick.route(callers.first,schema)
raise unless sql==origin["sql"] && site.location.start_offset==origin["site"] && site.name.to_s==origin["callee"]
pick = callers.first.body.body.first.statements.body.first.value
raise unless [pick.location.start_offset,pick.location.end_offset]==span.take(2)
raise unless origin["projected_input"]==false && entry["boot"]==data["boot"]
literal = expr.dump
files = [helper,model,"arel.rbs"].to_h { |rel| [rel,File.read(File.join(root,rel))] }
[[model,owner,"pick","::String?"],["arel.rbs","::Arel","self.sql",literal]].each do |rel,target,name,type|
  declarations = RBS::Parser.parse_signature(files[rel]).last.select { _1.name.to_s==target }
  raise unless declarations.one?
  methods = declarations.first.members.grep(RBS::AST::Members::MethodDefinition).select { _1.location.source.start_with?("def #{name}: ") }
  raise unless methods.one?
  lines = files[rel].lines
  index = methods.first.location.start_line-1
  head = "  def #{name}: "
  raise unless lines[index].start_with?(head)
  lines[index] = head+"(#{literal}) -> #{type}\n"+" "*(head.size-2)+"| "+lines[index].delete_prefix(head)
  files[rel] = lines.join
end
old = entry.fetch("after")
fresh = old.sub("(untyped ","(::String ")
raise unless fresh != old && files[helper].lines.map(&:chomp).count(old)==1
files[helper] = files[helper].sub(old) { fresh }
entry["after"] = fresh
origin.merge!("projected_input"=>true,query_site:inner.first.first,pick_site:span,relation:owner,
  additional:"Arel.sql without binds preserves exact String value; standard single pick, no override, mutation or custom column cast. Withdraw on text, schema, adapter or dispatch changes.")
raise if File.exist?(out)
files.each do |rel,src|
  RBS::Parser.parse_signature(src)
  FileUtils.mkdir_p(File.dirname(File.join(out,rel)))
  File.write(File.join(out,rel),src)
end
File.write(out+".json",JSON.generate(data))
