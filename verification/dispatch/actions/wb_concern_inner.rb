require "prism"
require "json"
require "digest"
root,hosts,out,*reports=ARGV
raise unless reports.size==2
rows=JSON.parse(File.read(hosts)).fetch("rows")
files=reports.map { |r| JSON.parse(File.read(r)).fetch("files").to_h { |f| [f["path"],f] } }
edges=[]
rows.each do |source|
  path=source["site"].first
  source["possible_self_sends"].each do |name,line,col|
    target=rows.find { |t| t["owner"]==source["owner"] && t["name"]==name }
    next unless target
    tree=Prism.parse_file(root+"/"+path)
    meth=tree.value.breadth_first_search { |n| Prism::DefNode===n && n.name.to_s==source["name"] && Digest::SHA256.hexdigest(n.slice)==source["body"] }
    raise unless meth
    stack=[meth.body]
    hit=[]
    until stack.empty?
      n=stack.pop
      next if [Prism::BlockNode,Prism::DefNode,Prism::ClassNode,Prism::ModuleNode,Prism::SingletonClassNode,Prism::LambdaNode].any? { |k| k===n }
      stack.concat(n.compact_child_nodes)
      next unless Prism::CallNode===n && n.name.to_s==name && n.receiver.nil? && !n.safe_navigation?
      hit<<n if [n.location.start_line,n.location.start_column]==[line,col]
    end
    next unless hit.one?
    loc=hit.first.location
    next unless files.all? do |f|
      calls=f.fetch(path).fetch("calls").select do |c|
        c["method_name"]==name && c["start"].values_at("line","column")==[line,col] &&
          c["end"].values_at("line","column")==[loc.end_line,loc.end_column]
      end
      calls.one? && calls.first["kind"]=="no_method"
    end
    candidates=source["contexts"].map do |s|
      t=target["contexts"].find { |r| r["receiver"]==s["receiver"] }
      [s["receiver"],!!(s["conditional"] && t && t["conditional"] && s["body_lost"].empty? && t["body_lost"].empty?)]
    end
    normal=target["slots"].to_h["result"]
    usable=candidates.any? && candidates.all?(&:last) && normal && normal!="untyped"
    edges<<{site:[path,line,col],caller:source["name"],owner:target["owner"],callee:name,visibility:target["visibility"],
      candidates:candidates,conditional_result:usable ? normal : nil}
  end
end
# A callee may itself depend on a withdrawn implicit send.
loop do
  changed=false
  edges.each do |edge|
    next unless edge[:conditional_result]
    if edges.any? { |other| other[:owner]==edge[:owner] && other[:caller]==edge[:callee] && !other[:conditional_result] }
      edge[:conditional_result]=nil
      changed=true
    end
  end
  break unless changed
end
p [edges.size,edges.count { |e| e[:conditional_result] },edges.count { |e| e[:visibility]=="private" }]
File.write(out,JSON.pretty_generate(edges:edges,inputs:[hosts,*reports].map { |f| Digest::SHA256.file(f).hexdigest },
  requires:["host ledger assumptions, no receiver change, callee result contract valid for all supplied arguments",
    "normal returns only; recheck all body dependencies before use"],verified:false,rename:false))
