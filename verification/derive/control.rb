# frozen_string_literal: true
require_relative "inventory"
require "open3"

root,chain,out = ARGV
Dir.mkdir(out)
rows = Inventory.sources(root)
prior = JSON.parse(File.read("#{chain}/predicates/predicates.json")).fetch("arms").first.fetch("actual")
ids = rows.flat_map { |r| (0..r[:params].size).map { JSON.generate([*r.values_at(:key,:path,:sha,:site),_1]) } }
raise unless ids == prior.map(&:first)
counts = rows.map { _1[:key] }.tally
base = File.binread("#{chain}/predicates/arm0.rbs")
text = base.dup
plans = []
rows.each do |r|
  owner,side,name = r[:key]
  next unless side == :instance && r[:params].empty? && counts[r[:key]] == 1
  node = r[:node]
  next unless !node.receiver && Prism::StatementsNode === node.body
  tail = node.body.body.last
  store = Prism::InstanceVariableWriteNode === tail && tail.name == :@title_h1
  literal = store ? tail.value : tail
  next unless Prism::TrueNode === literal || Prism::FalseNode === literal
  lines = node.body.body[0...-1].map do |n|
    if Prism::UnlessNode === n && n.slice == "return false unless #{n.predicate.slice}" &&
        Prism::CallNode === n.predicate && !n.predicate.receiver && !n.predicate.arguments && !n.predicate.block
      {key:"",expr:n.predicate.slice}
    elsif Prism::InstanceVariableWriteNode === n && !n.value.breadth_first_search { |x|
        [Prism::ReturnNode,Prism::BreakNode,Prism::NextNode,Prism::BlockNode,Prism::RescueNode].any? { _1 === x } }
      {key:n.name.to_s,expr:n.value.slice}
    end
  end
  next if lines.include?(nil)
  raw = File.binread("#{root}/#{r[:path]}")
  next unless raw.lines.take(r[:site].first-1).grep(/^  (private|protected|public)\s*$/).last&.strip.to_s.match?(/\A(public)?\z/)
  next unless raw.lines.grep(/^class /).first&.split&.fetch(1,nil) == owner.delete_prefix("::")
  id = JSON.generate([*r.values_at(:key,:path,:sha,:site),0])
  existing = prior.assoc(id).last
  decl = "class #{owner}\n  def #{name}: () -> bool\nend\n"
  if existing
    raise unless existing == "bool" && base.include?(decl)
  else
    text << decl
  end
  plans << {id:id,owner:owner,parent:raw.lines.first.split.last,name:name,bindings:true,opaqueOK:true,lines:lines,blank:node.slice.include?("\n\n    #{tail.slice}\n"),store:store,value:Prism::TrueNode === literal,
    offset:r[:site][1],src:raw.bytes,position:text.index(decl),existing:!!existing}
end
raise if plans.empty?
path = "#{out}/candidate.rbs"
File.binwrite(path,text)
parsed = RBS::Parser.parse_signature(File.binread(path)).last
plans.each do |p|
  matches = parsed.select { _1.name.to_s == p[:owner] }.flat_map(&:members).select { _1.name == p[:name] }
  raise unless matches.one? && matches.first.kind == :instance && !matches.first.visibility &&
    matches.first.overloads.one? && matches.first.overloads.first.method_type.to_s == "() -> bool"
end
bad = plans.map { _1.merge(offset:_1[:offset]+1) } + plans.map { _1.merge(position:_1[:position]+1) }
bad << plans.first.merge(value:!plans.first[:value])
bad += plans.map { _1.merge(bindings:false) }
bad += plans.map { |p| p.merge(src:[88]+p[:src].drop(1)) }
bad += plans.map { |p| p.merge(parent:"OtherBase") }
bad += plans.map do |p|
  altered = p[:src].dup
  altered[p[:offset]-1] = 9
  p.merge(src:altered)
end
cut = plans.map { _1.merge(opaqueOK:false) }
q = "#{out}/control.json"
File.write(q,JSON.generate({plans:plans+bad+cut,sig:File.binread(path).bytes}))
log,ok = Open3.capture2("bash","#{__dir__}/joint_lean.sh",q,"control")
File.write("#{out}/audit.log",log)
raise log unless ok.success? && JSON.parse(log.lines.last) == [true]*plans.size+[false]*bad.size+plans.map { _1[:lines].empty? }
added = plans.reject { _1[:existing] }.map { _1[:id] }
actual = prior.map { |id,t| [id,added.include?(id) ? "bool" : t] }
File.write("#{out}/actual.json",JSON.generate(actual))
p [plans.map { _1[:name] },added.size,actual.count(&:last),actual.size]
