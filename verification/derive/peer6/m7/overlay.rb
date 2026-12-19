def apply_overlay(prior,out,rows,expected,decoded,rules,withdraw: [],yields: {},binders: {},replace_from: {})
  FileUtils.cp_r("#{prior}/sig",out)
  rules.each do |i,(type,*)|
    r=rows.fetch(i-2)
    owner,kind,name,slot=r["key"]
    path=r.fetch("path")
    from=withdraw.include?(i) ? r.fetch("type") : replace_from.fetch(i,"untyped")
    raise unless r.values_at("line","type","decoded")==[i,from,from]
    raise unless (type=="untyped")==withdraw.include?(i)
    e=expected.fetch(rows.map{|x|x["key"].take(3)}.uniq.index(r["key"].take(3)))
    raise unless JSON.parse(e["key"])==[path,owner,kind,name] && e["branches"].one?
    old=e["branches"].first
    src=Regexp.escape(from)
    kw=/(?<=[( ])(\??#{Regexp.escape(slot)}: )#{src}(?=[,)])/
    ty=old.sub(slot=="return" ? /(?<= -> )#{src}$/ : /(?<=[( *?])#{src}(?= #{Regexp.escape(slot)}\b)/,type)
    ty=old.sub(kw){Regexp.last_match(1)+type} if ty==old && slot!="return"
    ty=old.sub(/(?<=\*\*)#{src}(?=[,)])/,type) if slot=="**" && ty==old
    if binders.key?(i)
      raise unless slot!="return" && ty!=old && !old.start_with?("[")
      ty=binders.fetch(i)+" "+ty
    end
    if yields.key?(i)
      raise unless slot=="return" && %w[R R?].include?(type) && ty.end_with?(" ?{ (?) -> untyped } -> #{type}")
      ty="[R] "+ty.sub(" ?{ (?) -> untyped } -> #{type}"," { (#{yields.fetch(i)}) -> R } -> #{type}")
    end
    file="#{out}/sig/#{path}"
    text=File.read(file)
    ms=RBS::Parser.parse_signature(text).last.fetch(0).members.grep(RBS::AST::Members::MethodDefinition)
    matches=ms.select{|m|m.name.to_s==name && m.kind==(kind=="true" ? :singleton : :instance)}
    raise unless matches.one? && matches.first.overloads.one?
    raw=matches.first.overloads.first.method_type
    raise unless raw.to_s==old && ty!=old
    loc=raw.location
    raise unless text[loc.start_pos...loc.end_pos]==loc.source
    text[loc.start_pos...loc.end_pos]=ty
    File.write(file,text)
    e["branches"]=[ty]
    r.merge!("decoded"=>type,"type"=>type,"status"=>(withdraw.include?(i) ? "unknown" : "fill"))
    origins=RBS::Parser.parse_signature(text).last.select{|decl|[owner,owner+"::_Record"].include?(decl.name.to_s)}
    raise unless origins.first.name.to_s==owner
    decoded.each do |row|
      f,o,k,n=JSON.parse(row.fetch("key"))
      next unless f==path
      raise unless o==owner && %w[true false].include?(k)
      members=origins.flat_map(&:members).grep(RBS::AST::Members::MethodDefinition).select{|m|m.name.to_s==n && m.kind==(k=="true" ? :singleton : :instance)}
      raise unless members.one?
      m=members.first
      row.merge!("visibility"=>m.visibility.to_s,"branches"=>m.overloads.map{|b|b.method_type.to_s})
    end
  end
  raise unless expected==decoded
  File.write("#{out}/certificate.json",JSON.generate([expected,decoded]))
  File.write("#{out}/decoded.json",JSON.pretty_generate(rows))
  p rows.group_by{|r|r["key"].take(3)}.values.map{|g|g.count{|r|r["type"].include?("untyped")}.then{|n|n==0 ? :full : n==g.size ? :missing : :partial}}.tally
end
