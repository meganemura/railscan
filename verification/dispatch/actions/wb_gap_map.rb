require "rbs"
require "json"
root,tsv,out=ARGV
rows=File.readlines(tsv,chomp:true).map{|x|x.split("\t")}
raise unless rows.size==943
index=Hash.new{|h,k|h[k]=[]}
Dir.glob(root+"/**/*.rbs").each do |path|
  RBS::Parser.parse_signature(File.read(path)).last.each do |decl|
    next unless decl.respond_to?(:members)
    decl.members.grep(RBS::AST::Members::MethodDefinition).each do |m|
      iface=RBS::AST::Declarations::Interface===decl
      owner=decl.name.to_s.sub(/::_(Record|Unsaved)\z/,"")
      key=[owner,m.kind==:singleton ? "true" : "false",m.name.to_s]
      index[key]<<[iface ? "interface" : "direct",decl.name.to_s,m.location.start_line,m.overloads.first&.method_type&.type&.return_type.to_s]
    end
  end
end
gaps=[]
rows.group_by{|r|r.take(3)}.each do |key,group|
  next unless group.all?{|r|r.last=="untyped"}
  matches=index[key]
  kind=if matches.empty?
    "missing"
  elsif matches.any?{|m|m.first=="direct"}
    matches.any?{|m|m.last=="void"} ? "void" : "direct"
  else
    "interface"
  end
  gaps<<[key,kind,matches]
end
File.write(out,JSON.pretty_generate(gaps))
p gaps.map{|r|r[1]}.tally
gaps.each{|k,v,m|p [k.last,v,m.map(&:last)] unless v=="direct"}
