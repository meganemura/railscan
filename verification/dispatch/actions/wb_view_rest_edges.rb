require "json"
require "prism"
require "digest"
boot,ledger,out=ARGV
j=JSON.parse(File.read(ledger))
raise unless Digest::SHA256.file(boot).hexdigest==j.fetch("pins").first
facts=JSON.parse(File.read(boot))
ns=facts.fetch("namespaces").to_h{|n|[n["name"],n]}
templates=facts.fetch("templates").group_by{|t|t["path"]}
def unique(xs)
  raise unless xs.one?
  xs.first
end
hold=ENV.fetch("HOLD","").split(",")
rows=j.fetch("rows").select{|r|r.dig("slot","reason")=="anonymous_typed"}.flat_map do |r|
  owner,_,name=r.dig("slot","key")
  raise unless r["target"]=="#{owner}##{name}" && r.dig("slot","type")=="::String"
  facts["templates"].filter_map do |t|
    next unless t["code"]&.include?(name)
    tree=Prism.parse(t["code"])
    raise unless tree.success?
    calls=[]
    tree.value.breadth_first_search do |n|
      calls<<n if Prism::CallNode===n && n.name.to_s==name
      false
    end
    call=unique(calls)
    raise if call.receiver
    hash=call.arguments.arguments.last
    raise unless Prism::KeywordHashNode===hash
    arg=unique(hash.elements)
    raise unless Prism::AssocNode===arg && Prism::SymbolNode===arg.key && Prism::StringNode===arg.value
    host=unique(t.fetch("owners"))
    view=unique(facts.fetch("views").select{|v|v["owner"]==host})
    raise if view.fetch("helper_methods").any?{|m|m["name"]==name}
    helpers=view.fetch("helpers")
    idx=helpers.index(owner.delete_prefix("::")) or raise
    prefix=helpers.take(idx+1)
    hits=prefix.select do |h|
      n=ns.fetch(h)
      raise unless n.fetch("prepends").empty?
      n.fetch("defined_methods").any?{|m|m["name"]==name && !m["singleton"]}
    end
    raise unless hits==[prefix.last]
    paths=t["rendered_by"] || [t["path"]]
    entries=paths.map do |path|
      parent=unique(templates.fetch(path))
      action=unique(parent.fetch("default_render")).delete_prefix(host+"#")
      routes=facts.fetch("routes").select{|x|x["controller"]==host && x["action"]==action && !x["reason"]}
      raise if routes.empty?
      [path,action,routes.map{|x|x["line"]}]
    end
    deps=[host,*prefix]
    {template:t["path"],offset:call.location.start_offset,keyword:arg.key.unescaped,
     entries:entries,prefix:prefix,host:host,missing:deps&hold,
     candidate:(r["target"] if (deps&hold).empty?),literal:"::String"}
  end
end
raise unless rows.size==4 && rows.sum{|r|r[:entries].size}==7
p rows.map{|r|r[:candidate]}.tally
File.write(out,JSON.pretty_generate({rows:rows,ledger:Digest::SHA256.file(ledger).hexdigest,
  assumes:%w[render_edges helper_order no_indirect_shadow no_singleton_override stable_generation],
  complete:false,rename:false}))
