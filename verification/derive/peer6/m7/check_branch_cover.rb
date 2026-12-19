def atoms(t)
  case t
  when RBS::Types::Union then t.types.flat_map{|x|atoms(x)}
  when RBS::Types::Optional then atoms(t.type)+["nil"]
  else [t.to_s]
  end
end
def check_branch_cover(a,routes,out,source: out)
  certs=routes.map do |id,paths|
    row=a.fetch(id-2)
    owner,side,name,slot=row.fetch("key")
    decls=RBS::Parser.parse_signature(File.read("#{source}/sig/#{row.fetch("path")}")).last
    ms=decls.select{|c|c.name.to_s==owner}.flat_map(&:members).grep(RBS::AST::Members::MethodDefinition)
    hits=ms.select{|m|m.name.to_s==name && m.kind==(side=="true" ? :singleton : :instance)}
    raise unless hits.one? && hits.first.overloads.one?
    f=hits.first.overloads.first.method_type.type
    ty=case slot
    when "return" then f.return_type
    when "args" then f.rest_positionals.type
    when "token" then f.optional_positionals.find{|p|p.name==:token}.type
    when "metadata" then f.rest_keywords.type
    when "name" then f.required_keywords.fetch(:name).type
    else f.required_positionals.find{|p|p.name.to_s==slot}.type
    end
    {paths:paths,result:atoms(ty)}
  end
  bad=certs.flat_map do |c|
    c[:result].map{|x|c.merge(result:c[:result]-[x])}+[c.merge(result:c[:result]+["untyped"])]
  end
  file="#{out}/cover.json"
  File.write(file,JSON.pretty_generate(certs+bad))
  log,ok=Open3.capture2e("lean","--run",File.join(__dir__,"BranchCover.lean"),file)
  puts log
  raise unless ok.success? && !log.include?("sorryAx") && JSON.parse(log.lines.last)==[true]*certs.size+[false]*bad.size
end
