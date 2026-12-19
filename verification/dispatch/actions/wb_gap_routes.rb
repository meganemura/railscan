require "json"
require "rbs"
root,table,left,right,out=ARGV
rows=File.readlines(table,chomp:true).map{|l|l.split("\t")}
raise unless rows.size==943
index=Hash.new{|h,k|h[k]=[]}
Dir.glob(root+"/**/*.rbs").each do |file|
  RBS::Parser.parse_signature(File.read(file)).last.each do |d|
    next unless d.respond_to?(:members)
    d.members.grep(RBS::AST::Members::MethodDefinition).each do |m|
      fun=m.overloads.first&.method_type&.type or next
      key=[d.name.to_s.delete_suffix("::_Record"),(m.kind==:singleton).to_s,m.name.to_s]
      index[key]<<[d.name.to_s,fun.return_type.to_s,fun.rest_positionals&.type&.to_s,fun.rest_keywords&.type&.to_s]
    end
  end
end
reports=[left,right].map do |path|
  out_map=Hash.new{|h,k|h[k]=[]}
  JSON.parse(File.read(path)).fetch("files").each do |f|
    next unless f["kind"]=="ruby" && f["status"]=="typed"
    f.fetch("calls").each do |c|
      next unless c["kind"]=="typed" && c["method_decls"]&.one?
      out_map[c["method_decls"].first]<<[f["path"],*c.values_at("start","end","method_name")]
    end
  end
  out_map
end
data=rows.filter_map do |owner,singleton,name,slot,type|
  next unless type=="untyped"
  decls=index[[owner,singleton,name]]
  key=owner+(singleton=="true" ? "." : "#")+name
  a,b=reports.map{|r|r[key].tally}
  sites=(a.keys & b.keys).select{|k|a[k]==1 && b[k]==1}
  group=if decls.empty?
    "missing"
  elsif decls.all?{|d|d.first!=owner}
    "record_only"
  elsif slot=="result" && decls.any?{|d|d[1]=="void"}
    "void"
  elsif %w[param:* param:**].include?(slot)
    i=slot=="param:*" ? 2 : 3
    decls.any?{|d|d[i] && d[i]!="untyped"} ? "typed_rest" : "rest"
  else
    "direct"
  end
  {key:key,slot:slot,group:group,decls:decls,sites:sites}
end
File.write(out,JSON.pretty_generate(data))
p data.group_by{|d|d[:group]}.transform_values{|v|[v.size,v.count{|d|d[:sites].any?}]}
p data.select{|d|d[:group]=="direct" && d[:sites].any?}.map{|d|[d[:key],d[:sites].size]}.uniq.sort_by{|k,n|-n}.take(10)
