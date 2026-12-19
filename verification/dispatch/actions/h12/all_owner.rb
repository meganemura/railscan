raise "Use scopes.rb separately for the synthetic comparison" if ENV["SYNTHETIC_ALL"]=="1"
require_relative "scopes"
out=ARGV.fetch(0)
rows=JSON.parse(File.read("#{out}/scope-flow.json")).fetch("rows").select{|r|r["decl"].first.end_with?("#all")}
records=rows.select{|r|r["active"]}.group_by{|r|r["path"]}.map do |path,group|
  src=File.read("#{out}/#{path}")
  tree=Prism.parse(src).value
  sites=group.map do |row|
    x=row.fetch("site")
    node=tree.breadth_first_search{|n|Prism::CallNode===n && n.name==:all && n.location.start_line==x["line"] && n.location.start_column==x["column"]}
    raise row.inspect unless node && !node.arguments && !node.block && (!node.receiver || node.receiver.slice==row["model"])
    [node.location.start_offset,node.slice,"::#{row['model']}::ActiveRecord_Relation"].join("\t")
  end
  [path,*sites].join("\n")+"\n\n"+src
end
File.write("#{out}/classes.tsv",records.join("\0"))
