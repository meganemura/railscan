load File.join(__dir__,"vote279.rb")
root=ARGV.fetch(0)
sources,_,_,pins=Inputs238.read(root,"verify230")
held=ENV.fetch("HOLD","").split(",")
rows=JSON.parse(File.read("#{root}/vote279-proof.json")).fetch("proof")
records=File.read("#{root}/merged.tsv").split("\0")
rows.each do |row|
  path=row.fetch("path")
  src=sources.fetch(path)
  model=path.end_with?("/stories_controller.rb") ? "Story" : "Comment"
  name=model.downcase
  method=Prism.parse(src).value.breadth_first_search{|n|Prism::DefNode===n && n.name.to_s==row["action"]}
  statements=method.body.body
  vote=statements.find{|n| Prism::CallNode===n && n.receiver&.slice=="Vote" && n.name==:on}
  raise unless vote
  site=vote.arguments.arguments.first.elements.find{|p|p.key.unescaped==name}.value
  raise unless site.slice=="@#{name}"
  guard=statements[statements.index(vote)-1]
  next unless Prism::IfNode===guard && Prism::ReturnNode===guard.statements.body.first && guard.subsequent.nil?
  deps=case guard.predicate.slice
  when "@story.subhead?"
    %w[no_array_subhead no_nil_subhead ordinary_missing]
  when "!@user.can_flag?(@story)"
    %w[exact_can_flag standard_is_a no_comment_substitution standard_negation]
  else next
  end
  deps+=%w[stable_after_guard target_domain ordinary_control stable_lookup]
  # The postcondition cannot type the receiver of its own guard.
  row["late"]={deps:,offset:site.location.start_offset,line:site.location.start_line,
    guard:guard.predicate.slice,active:!held.intersect?(deps)}
  next if held.intersect?(deps) || row["target"]
  at=records.index{|r|r.lines.first.chomp==path}
  header,body=records.fetch(at).split("\n\n",2)
  raise unless body==src
  label=[site.location.start_offset,site.slice,"::#{model}"].join("\t")
  raise if header.lines.map(&:chomp).include?(label)
  records[at]=header+"\n"+label+"\n\n"+src
end
File.write("#{root}/merged.tsv",records.join("\0"))
File.write("#{root}/vote286-proof.json",JSON.pretty_generate({pins:,rows:,held:}))
p rows.select{|r|r["path"].end_with?("/stories_controller.rb")}.map{|r|[r["action"],r["before"],r["target"],r.dig("late",:active)]}
