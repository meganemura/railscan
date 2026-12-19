require "prism"
require "json"
require "digest"
root,hosts,out,*reports=ARGV
raise unless reports.size==2
rows=JSON.parse(File.read(hosts)).fetch("rows").to_h { |r| ["::"+r["owner"]+"#"+r["name"],r] }
trees={}
missing=[]
data=reports.map do |file|
  calls=JSON.parse(File.read(file)).fetch("files").flat_map do |f|
    unless Array===f["calls"]
      missing<<[file,f["path"],f["status"]]
      next []
    end
    f.fetch("calls").filter_map do |c|
      next if (Array(c["method_decls"]) & rows.keys).empty?
      [[f["path"],c["start"].values_at("line","column"),c["end"].values_at("line","column"),c["method_name"]],
       c.values_at("kind","receiver_type","method_decls")]
    end
  end
  raise unless calls.to_h.size==calls.size
  calls.to_h
end
sites=(data[0].keys | data[1].keys).map do |key|
  path,start,finish,name=key
  pair=data.map { |d| d[key] }
  next [key,"checker_difference",pair] unless pair.uniq.one?
  kind,type,decls=pair.first
  next [key,"multiple_or_untyped",pair] unless kind=="typed" && decls.one?
  row=rows.fetch(decls.first)
  tree=trees[path] ||= Prism.parse_file(root+"/"+path)
  raise unless tree.success?
  matches=[]
  tree.value.statements.body.grep(Prism::ClassNode).each do |klass|
    next unless Prism::StatementsNode===klass.body
    klass.body.body.grep(Prism::CallNode).each do |n|
      next unless n.name.to_s==name && !n.receiver
      loc=n.location
      next unless [loc.start_line,loc.start_column]==start && [loc.end_line,loc.end_column]==finish
      matches<<klass.constant_path.slice.delete_prefix("::")
    end
  end
  receiver=type[/\Asingleton\(::([\w:]+)\)\z/,1]
  receiver=matches.first if type=="self" && matches.one?
  if !receiver && type.include?(" & ::#{row.fetch("owner")})")
    mod=tree.value.statements.body.grep(Prism::ModuleNode).find { |m| m.constant_path.slice==row["owner"].delete_suffix("::ClassMethods") }
    calls=mod ? mod.body.body.grep(Prism::DefNode).filter_map { |m| m.body&.body&.last if !m.receiver && Prism::StatementsNode===m.body } : []
    hit=calls.select do |n|
      l=n.location
      Prism::CallNode===n && n.name.to_s==name && n.receiver&.slice=="self.class" &&
        [l.start_line,l.start_column]==start && [l.end_line,l.end_column]==finish
    end
    if hit.one? && row["instances"].any? && row["instances"].sort==row["contexts"].map { |c| c["receiver"] }.sort && row["visibility"]=="public"
      status=row["contexts"].all? { |c| c["conditional"] } ? "conditional_family" : "withdrawn"
      next [key,status,decls.first,row["instances"]]
    end
  end
  context=row["contexts"].find { |c| c["receiver"]==receiver }
  state=if !context
    "receiver_open"
  elsif !context["conditional"]
    "withdrawn"
  elsif row["visibility"]!="public" && !matches.one?
    "visibility_open"
  else
    "conditional"
  end
  [key,state,decls.first,receiver]
end
counts=sites.map { |s| s[1] }.tally
p counts
File.write(out,JSON.pretty_generate(counts:counts,missing:missing,sites:sites,inputs:[hosts,*reports].map { |f| Digest::SHA256.file(f).hexdigest },
  requires:["same pinned source and reports, sound singleton annotations, ordinary class body self, closed instance family and standard Object#class"],
  limits:["declaration intersection only, no claim about other sends, method execution or rename"],verified:false))
