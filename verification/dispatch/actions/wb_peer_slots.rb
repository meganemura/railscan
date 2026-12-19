require "json"
require "rbs"
require "digest"
full,base,local,peer,out=ARGV
raise unless Digest::SHA256.file(peer).hexdigest=="64d41f43b372d673faa41da5800e3b1b43c68c63afa12097a6d833971160d2d1"
def read(path)
  rows=File.readlines(path,chomp:true).map { |l| a,b,c,d,t=l.split("\t",5); [[a,b=="true",c,d],t] }
  raise unless rows.size==943 && rows.to_h.size==943
  rows.to_h
end
before=read(base)
after=read(local)
raise unless before.keys==after.keys
keys=JSON.parse(File.read(full+"/facts.json")).fetch("namespaces").flat_map do |ns|
  ns["defined_methods"].map { |m| [["::"+ns["name"],m["singleton"],m["name"]],m["parameters"]] }
end.to_h
rows={}
RBS::Parser.parse_signature(File.read(peer)).last.each do |decl|
  decl.members.grep(RBS::AST::Members::MethodDefinition).each do |m|
    key=[decl.name.to_s,m.kind==:singleton,m.name.to_s]
    params=keys.fetch(key)
    raise unless m.overloads.one?
    fn=m.overloads.first.method_type.type
    args=fn.required_positionals+fn.optional_positionals+fn.trailing_positionals
    names=params.filter_map { |kind,n| n if %w[req opt].include?(kind) }
    raise key.inspect unless names.size==args.size
    slots={"result"=>fn.return_type}
    args.zip(names).each { |p,n| slots["param:"+n]=p.type }
    fn.required_keywords.merge(fn.optional_keywords).each { |k,p| slots["param:"+k.to_s]=p.type }
    slots.each do |slot,t|
      k=key+[slot]
      next if t.to_s=="untyped" || (key.last=="initialize" && t.to_s=="void")
      raise if rows.key?(k)
      rows[k]=[before.fetch(k),after.fetch(k),t.to_s]
    end
  end
end
groups=rows.group_by { |_,(a,b,t)| a!="untyped" ? :existing : b=="untyped" ? :open : b==t ? :same : :different }
File.write(out,JSON.pretty_generate(groups))
p groups.transform_values(&:size)
p groups[:different]&.first(4)
