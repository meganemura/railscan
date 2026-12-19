require "json"
require "digest"
require "prism"
root,input,out=ARGV
raise unless IO.popen(["git","-C",root,"rev-parse","HEAD"], &:read).strip=="45422f2d243e364d9ec69baae28eafca5f330164"
raise unless system("git","-C",root,"diff","--quiet","HEAD","--","app","config/routes.rb")
audit=JSON.parse(File.read(input))
rows=audit.fetch("rows").select { _1["status"]=="review" }
routes=Digest::SHA256.file(root+"/config/routes.rb").hexdigest
def classify(row,node)
  results=row["signatures"].flat_map(&:last).uniq
  args=node.arguments&.arguments || []
  if row["decl"].end_with?("#where",".where") && args.one? && Prism::KeywordHashNode===args.first
    fixed=args.first.elements.select { |e| Prism::AssocNode===e && Prism::SymbolNode===e.key }
    if fixed.any? && results.size==2 && results.one? { _1.end_with?("::_WhereChain") }
      return [:nonempty_keywords,results.reject { _1.end_with?("::_WhereChain") },fixed.map { _1.key.unescaped }]
    end
  end
  if node.name==:find && args.one? && Prism::CallNode===args.first && args.first.name==:[] && args.first.receiver&.slice=="params"
    k=args.first.arguments.arguments.first
    return [:route_only,results,[k.unescaped]] if Prism::SymbolNode===k
  end
  [:hold,results,[]]
end
rows.each do |r|
  file,start,finish,name=r.fetch("key")
  src=File.read(File.join(root,file))
  ast=Prism.parse(src)
  raise unless ast.success?
  found=[]
  ast.value.breadth_first_search do |n|
    if Prism::CallNode===n && n.name.to_s==name
      loc=n.location
      found << n if [loc.start_line,loc.start_column,loc.end_line,loc.end_column]==[start["line"],start["column"],finish["line"],finish["column"]]
    end
    false
  end
  r["source"]=Digest::SHA256.hexdigest(src)
  r["decision"]=found.one? ? classify(r,found.first) : [:unmatched,nil,[]]
end
p rows.map { _1["decision"].first }.tally
File.write(out,JSON.pretty_generate({rows:rows,routes:routes,inputs:audit["inputs"],
  nonempty_keywords:"conditional standard relation where, named pair excludes no-argument branch, not argument validity",
  route_only:"retain all candidates pending path coverage, scalar segment and no replacement",
  invalidate:"source, route, lookup, overload or keyword forwarding change",verified:false,rename:false}))
