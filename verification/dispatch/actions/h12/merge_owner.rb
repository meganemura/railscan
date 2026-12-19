require_relative "all_owner"
out=ARGV.fetch(0)
rows=JSON.parse(File.read("#{out}/scope-flow.json")).fetch("rows").select{|r|r["decl"].first.end_with?("#merge")}
records=rows.select{|r|r["active"]}.group_by{|r|r["path"]}.map do |path,group|
  src=File.read("#{out}/#{path}")
  tree=Prism.parse(src).value
  sites=group.map do |row|
    x=row.fetch("site")
    hits=[]
    tree.breadth_first_search do |n|
      hits<<n if Prism::CallNode===n && n.name==:merge && n.location.start_line==x["line"] && n.location.start_column==x["column"]
      false
    end
    raise row.inspect unless hits.one? && hits.first.arguments.arguments.one? && !hits.first.block
    rhs=hits.first.arguments.arguments.first
    model=rhs.slice.split(".").first
    raise unless row["arguments"].first["type"]=="::#{model}::ActiveRecord_Relation"
    [rhs.location.start_offset,model,"merge:"+row["receiver"]].join("\t")
  end
  [path,*sites].join("\n")+"\n\n"+src
end
File.write("#{out}/merges.tsv",records.join("\0"))
