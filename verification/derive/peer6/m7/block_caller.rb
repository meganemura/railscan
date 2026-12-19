require_relative "forward_catalog"
facts,base,out=ARGV
f=JSON.parse(pin(facts,"b54a88c7de84149beb1087a8c0f31ea1e5f32fbe6ec2c4aba025f780e4a23f0b"))
rows=JSON.parse(pin("#{base}/links.json","2da297d162d4cd79b76d50da61780cda58c76fbbeee8e761f1c8301b36524068"))
by_name=rows.reject{|key,r|key[1].end_with?("::_View")}.to_h{|key,r|[key.last.to_sym,[key[1].delete_prefix("::"),r["arguments"]]]}
raise unless by_name.size==11
calls=[]
f["templates"].each do |t|
  next unless code=t["code"]
  tree=Prism.parse("def render_template\n"+code+"\nend")
  raise t["path"] unless tree.success?
  nodes=[tree.value]
  nodes.each do |n|
    nodes.concat(n.compact_child_nodes)
    next unless Prism::CallNode===n && by_name.key?(n.name)
    raise n.slice if n.receiver || !n.block.is_a?(Prism::BlockNode)
    helper,args=by_name.fetch(n.name)
    params=case n.block.parameters&.slice
    when nil then "ignore"
    when "|form|" then "one"
    else raise n.slice
    end
    owners=t.fetch("owners")
    covered=owners.any? && owners.all?{|o|f.fetch("views").any?{|v|v["owner"]==o && v["helpers"].include?(helper)}}
    calls<<{method:n.name,path:t["path"],offset:n.location.start_offset,owners:owners,covered:covered,
      params:params,args:args,locals:params=="one" ? ["::ActionView::Helpers::FormBuilder"] : []}
  end
end
raise unless calls.size==26
Dir.mkdir(out)
bad=calls.map{|c|c.merge(locals:["Other"])}
file="#{out}/calls.json"
File.write(file,JSON.generate(calls+bad))
log,ok=Open3.capture2e("lean","--run","#{__dir__}/BlockCaller.lean",file)
raise log unless ok.success? && !log.include?("sorryAx") &&
  JSON.parse(log.lines.last)==[true]*26+[false]*26
p [calls.map{|c|c[:params]}.tally,calls.map{|c|c[:covered]}.tally,calls.reject{|c|c[:covered]}.map{|c|c[:path]}.uniq]
unknown=calls.reject{|c|c[:covered]}
raise unless unknown.one? && unknown.first.values_at(:path,:method,:owners)==["app/views/leaves/_edit.html.erb",:leaf_item_tag,[]]
parents=f["templates"].select{|t|t["code"]&.include?('"leaves/edit"')}
raise unless parents.one? && parents.first["path"]=="app/views/leafables/create.turbo_stream.erb"
tree=Prism.parse("def render_template\n"+parents.first.fetch("code")+"\nend")
raise unless tree.success?
branch=tree.value.statements.body.first.body.body.first
raise unless Prism::IfNode===branch && Prism::ElseNode===branch.subsequent
expected=['turbo_stream.replace :dragged_item, partial: "leaves/edit", locals: { leaf: @leaf }',
          'turbo_stream.append :leaves, partial: "leaves/edit", locals: { leaf: @leaf }']
[branch.statements,branch.subsequent.statements].zip(expected).each do |node,expr|
  xs=[node]
  xs.each{|x|xs.concat(x.compact_child_nodes)}
  raise unless xs.grep(Prism::CallNode).one?{|x|x.slice==expr}
end
roots=parents.first.fetch("owners")+f["routes"].filter_map do |r|
  r["controller"] if r["action"]=="create" && %w[::SectionsController ::PicturesController ::PagesController].include?(r["controller"])
end
raise unless roots.uniq.size==4 && roots.all?{|x|x.match?(/\A::[A-Za-z]+Controller\z/)}
available=roots.select{|o|f["views"].any?{|v|v["owner"]==o && v["helpers"].include?("LeavesHelper")}}
proof=File.read("#{__dir__}/PartialOwner.lean")+"\nopen PartialOwner\n"
proof<<"example : closed #{roots.to_json} #{available.to_json} = true := by decide\n"
roots.each{|x|proof<<"example : closed #{roots.to_json} #{(available-[x]).to_json} = false := by decide\n"}
File.write("#{out}/Partial.lean",proof)
abort unless system("lean","#{out}/Partial.lean")
