require "prism"
require "json"
require "digest"

root=ARGV.fetch(0)
before,after=ARGV[1,2].map{|file|JSON.parse(File.read(file))}
facts=JSON.parse(File.read(ARGV.fetch(3)))["files"].to_h{|f|[f["path"],f]}
reference=ARGV.fetch(5)
trees={}
digests={}
writers=Hash.new{|h,k|h[k]=[]}
Dir["#{root}/app/**/*.rb"].sort.each do |path|
  file=path.delete_prefix(root+"/")
  digests[file]=Digest::SHA256.file(path).hexdigest
  parsed=Prism.parse_file(path)
  raise path unless parsed.success?
  trees[file]=parsed.value
  parsed.value.breadth_first_search do |n|
    if n.type.to_s.match?(/instance_variable_.*(write|target)_node/)
      writers[n.name.to_s]<<[file,n.location.start_offset]
    elsif Prism::CallNode===n && [:attr_writer,:attr_accessor,:attr].include?(n.name)
      n.arguments&.arguments&.each{|a|writers["@#{a.unescaped}"]<<[file,n.location.start_offset] if Prism::SymbolNode===a || Prism::StringNode===a}
    end
    false
  end
end
raise unless before.length==after.length
rows=before.zip(after).filter_map do |old,new_row|
  keys=%w[path line name owner singleton]
  raise unless old.values_at(*keys)==new_row.values_at(*keys)
  next unless old["body"]!="untyped" && new_row["body"]=="untyped"
  path,line,name,owner,single=old.values_at(*keys)
  row={site:old.values_at(*keys),previous:old["body"],verified:false}
  # The archive stores source and calls separately. Never reattach a
  # call by line and selector after its containing file has changed.
  next row.merge(hold:"stale source") unless digests[path] && Digest::SHA256.file(File.join(reference,path)).hexdigest==digests[path]
  nodes=trees.fetch(path).statements.body.grep_v(Prism::DefNode).select{|n|(Prism::ClassNode===n || Prism::ModuleNode===n) && "::#{n.constant_path.slice}"==owner}
  next row unless nodes.one?
  defs=nodes.first.body.body.grep(Prism::DefNode).select{|m|m.name.to_s==name && m.location.start_line==line && (single ? m.receiver&.slice=="self" : !m.receiver)}
  next row unless defs.one? && Prism::StatementsNode===defs.first.body && defs.first.body.body.one?
  write=defs.first.body.body.first
  next row unless Prism::InstanceVariableOrWriteNode===write
  slot=write.name.to_s
  row.merge!(slot:,writers:writers[slot])
  next row unless writers[slot]==[[path,write.location.start_offset]] && ENV["HOLD"]!=slot
  rhs=write.value
  case rhs
  when Prism::ArrayNode
    next row unless rhs.elements.any? && rhs.elements.all?{|v|Prism::StringNode===v}
    row.merge!(derived:"::Array[::String]",requires:["no incompatible element mutation after escape"],literal:rhs.slice)
  when Prism::CallNode
    next row unless rhs.name==:find_by! && Prism::ConstantReadNode===rhs.receiver && !rhs.block
    model="::#{rhs.receiver.name}"
    decl="#{model}.find_by!"
    calls=facts.fetch(path).fetch("calls").select{|c|c["method_name"]=="find_by!" && c["start"]=={"line"=>rhs.location.start_line,"column"=>rhs.location.start_column} && c["end"]=={"line"=>rhs.location.end_line,"column"=>rhs.location.end_column}}
    next row unless calls.one?
    c=calls.first
    next row unless c["kind"]=="typed" && c["method_decls"]==[decl] && c["receiver_type"]=="singleton(#{model})" && c["return_type"]==model
    row.merge!(derived:model,requires:["ordinary model find_by! returns record or raises","stable constant and generated dispatch"],call:c)
  end
  row
end
p [before.size,rows.size,rows.filter_map{|r|[r[:slot],r[:derived]] if r[:derived]}]
File.write(ARGV.fetch(4),JSON.pretty_generate({rows:,digests:,reference_calls:Digest::SHA256.file(ARGV.fetch(3)).hexdigest,requires:["reference dump matches reference sources","slot starts absent","no other writes including inherited, reflective and external writes","recompute on source or dispatch changes"],hold:ENV["HOLD"]}))
