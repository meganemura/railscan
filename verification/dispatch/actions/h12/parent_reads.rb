require "json"
require "prism"
require "digest"
out=ARGV.fetch(0)
data=JSON.parse(File.read("#{out}/nested-proof.json"))
held=data.fetch("held")
records=data["proof"].group_by{|r|r["path"]}.filter_map do |path,rows|
  src=File.read("#{out}/#{path}")
  raise unless Digest::SHA256.hexdigest(src)==data["pins"][path]
  tree=Prism.parse(src).value
  lines=rows.filter_map do |row|
    scope,line=row["scope"]
    meth=tree.breadth_first_search{|n|Prism::DefNode===n && n.name.to_s==scope && n.location.start_line==line}
    next unless Prism::StatementsNode===meth.body
    pos=row["pos"]
    expr=row["expr"]
    parent=expr.split("][")[0]+"]"
    node=meth.breadth_first_search{|n|n.location.start_line==pos["line"] && n.location.start_column==pos["column"] && n.slice==expr}
    target=meth.body.body.find{|s|s.location.start_offset<=node.location.start_offset && node.location.end_offset<=s.location.end_offset}
    next unless target
    witness=meth.body.body.find do |stmt|
      next false if stmt.location.start_offset>target.location.start_offset
      check=case stmt
      when Prism::IfNode,Prism::UnlessNode then stmt.predicate
      when Prism::CallNode then stmt.arguments&.arguments&.first if stmt.name.to_s.match?(/\A\w+=\z/) && !stmt.safe_navigation? && !stmt.equal?(target)
      end
      check=check.left if Prism::OrNode===check
      check=check.receiver if Prism::CallNode===check && %i[== empty?].include?(check.name)
      next false unless Prism::CallNode===check && check.name==:[] && check.receiver&.slice==parent && check.slice.match?(/\Aparams\[:\w+\]\[:\w+\]\z/)
      next false unless check.location.end_offset<=node.location.start_offset
      next false if stmt.equal?(target) && node.location.start_offset<stmt.predicate.location.end_offset
      row["witness"]=check.location.start_line
    end
    next unless witness
    row["parent_deps"]=row["deps"]+%w[stable_parameter_tree normal_dominance no_reentry]
    next unless (held&row["parent_deps"]).empty?
    label=row["active"] ? "::_ReadTree" : "::_ReadParent"
    row["parent_active"]=true
    [node.location.start_offset,"params","+::ActionController::Parameters",label].join("\t")
  end
  [path,*lines].join("\n")+"\n\n"+src unless lines.empty?
end
offsets=data["proof"].select{|r|r["parent_active"]}.map{|r|[r["path"],r["pos"]]}
# Keep nested results only where no parent receiver overlay applies.
remaining=File.read("#{out}/nested.tsv").split("\0").filter_map do |record|
  head,src=record.split("\n\n",2)
  path,*lines=head.lines(chomp:true)
  lines.reject!{|l|offsets.any?{|p,pos|p==path && l.to_i==src.lines.take(pos["line"]-1).sum(&:bytesize)+pos["column"]}}
  [path,*lines].join("\n")+"\n\n"+src unless lines.empty?
end
File.write("#{out}/remaining.tsv",remaining.join("\0"))
File.write("#{out}/parents.tsv",records.join("\0"))
File.write("#{out}/parent-proof.json",JSON.pretty_generate(data))
File.write("#{out}/sig/parents.rbs",<<~RBS)
  interface _ReadParent
    def `[]`: (::Symbol) -> ::ActionController::Parameters
  end
  interface _ReadTree
    def `[]`: (::Symbol) -> (::ActionController::Parameters & ::_RequestFields)
  end
RBS
p data["proof"].select{|r|r["parent_active"]}.map{|r|r["expr"]}
