require_relative "wb_callback_matrix"
root,full,dir,slots,out=ARGV
pins={"controller_callbacks"=>"f25016ada10b1f9b0e55b5a896bb44289dcc8ab3aed3415c4d1ab1d3c5406d6b",
 "callbacks"=>"8f69f2526606cd977482a1e14956066d9c18ae535231f090c627557448b65505"}
pins.each{|k,h|raise unless Digest::SHA256.file(dir+"/"+k+".rb").hexdigest==h}
boot=Digest::SHA256.file(full+"/facts.json").hexdigest
raise unless boot=="b54a88c7de84149beb1087a8c0f31ea1e5f32fbe6ec2c4aba025f780e4a23f0b"
image=Digest::SHA256.file(slots).hexdigest
raise unless image=="0f16b51017e61dcaacd199d96c54041769990eb3d0d813b1935400756e254d91"
types=File.readlines(slots,chomp:true).to_h{|l|a=l.split("\t",5);[a.take(4),a.last]}
hold=ENV.fetch("HOLD","").split(",")
rows=CallbackMatrix.build(JSON.parse(File.read(full+"/facts.json")),root,hold)
cache={}
edges=rows.group_by{|r|r.values_at(:owner,:action)}.flat_map do |entry,chain|
  chain.map do |r|
    deps=%w[standard_yield stable_chain normal_predicates]+[entry.join("#")+".dispatch"]
    must=r[:reason]=="candidate" && !r[:conditional] && !hold.intersect?(deps)
    row=r.merge(prefix_deps:deps,normal_before_body:must)
    next row unless must
    path,a,b=r.fetch(:target)
    cache[path] ||= begin
      tree=Prism.parse_file(root+"/"+path)
      raise unless tree.success?
      tree.value.statements.body.select{|n|Prism::ClassNode===n || Prism::ModuleNode===n}
    end
    owners=cache[path].select{|n|n.location.start_offset<a && n.location.end_offset>b}
    next row unless owners.one?
    decl=owners.first
    node=decl.body.body.find{|n|Prism::DefNode===n && n.location.start_offset==a && n.location.end_offset==b}
    next row unless node && node.body.is_a?(Prism::StatementsNode) && node.body.body.one?
    write=node.body.body.first
    next row unless Prism::InstanceVariableWriteNode===write && Prism::CallNode===write.value
    next row if write.breadth_first_search{|n|Prism::ReturnNode===n || Prism::BlockNode===n || Prism::EnsureNode===n}
    owner="::"+decl.constant_path.full_name.delete_prefix("::")
    type=types[[owner,"false",r[:name],"result"]]
    next row if !type || type.match?(/\b(untyped|bot|void)\b/) || hold.include?(owner+"#"+r[:name]+".return")
    row[:assignment]=[write.name,owner,type]
    # The exported before chain omits around wrappers. A final before
    # filter alone does not close the interval to the action body.
    if r[:index]==chain.length-1
      row[:gap_deps]=["no_intervening_effect",entry.join("#")+".gap"]
      row[:at_body]=[write.name,type] unless hold.intersect?(row[:gap_deps])
    end
    row
  end
end
p [edges.size,edges.count{|r|r[:normal_before_body]},edges.count{|r|r[:assignment]},edges.count{|r|r[:at_body]}]
File.write(out,JSON.generate({boot:,image:,pins:,edges:,hold:,verified:false,rename:false,
 requires:"this dispatch reached the actual framework yield, stable action and symbol resolution, standard terminator, no reentry, control escape, or wrapper bypass; at_body additionally needs no intervening effect",
 unknown:"direct action calls and pre-yield exits excluded from this conditional statement only"}))
