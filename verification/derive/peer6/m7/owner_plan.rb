require "json"
require "digest"
require "prism"
dir=ARGV.fetch(0)
app=File.expand_path("verification/targets/lobsters")
def checked(path,sha)
  raise path unless Digest::SHA256.file(path).hexdigest==sha
  JSON.load_file(path)
end
rows=checked("#{dir}/bundle.json","6c91d1e2e8e242c56f8472c218c50d407561a8241bcaa4bee1df79d8d5e04939").fetch("output")
attributes=checked("#{dir}/attributes.json","7ca5b698d74b32f46e45d9f42c1d1c346a1c69c115dbdb2031568f362ad7b85e")
fields=checked("#{dir}/parser.json","7c2486d8190ceb9c1ca9f74f0d508c93ba3af56ce857017fd7b2d1f91ab33560")
def lexical(node,parent,&block)
  if Prism::ClassNode===node || Prism::ModuleNode===node
    parent+="::#{node.constant_path.slice}"
  end
  yield node,parent
  node.compact_child_nodes.each{|c|lexical(c,parent,&block)}
end
plan=rows.map do |row|
  owner,name=row.values_at("owner","name")
  attr=attributes.find{|a|a["owner"]==owner && a["field"]==name.delete_suffix("=")}
  plain=fields.find{|f|f["owner"]==owner && f["name"]==name}
  site=attr||plain||fields.find{|f|f["owner"]=="::Search"}
  path,sha=site.values_at("path","sha")
  file="#{app}/#{path}"
  raise path unless Digest::SHA256.file(file).hexdigest==sha
  lines=[]
  lexical(Prism.parse_file(file).value,"") do |n,o|
    next unless o==owner
    if attr
      lines<<n.location.start_line if Prism::CallNode===n && n.slice==attr["source"]
    elsif plain
      if Prism::CallNode===n && n.name.to_s==plain.fetch("macro") &&
          n.arguments.arguments.any?{|a|a.slice==":#{name}"}
        lines<<n.location.start_line
      end
    elsif Prism::DefNode===n && n.name.to_s==name
      lines<<n.location.start_line
    end
  end
  raise [name,lines].inspect unless lines.one?
  [owner.delete_prefix("::"),name,name.end_with?("=")||name=="invalid" ? 1 : 0,path,sha,lines.first,!attr.nil?]
end
File.write("#{dir}/owner_plan.json",JSON.generate(plan))
