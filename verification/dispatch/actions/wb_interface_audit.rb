require "json"
require "rbs"
tsv,original,current,out=ARGV
raise if File.exist?(out)
slots=File.readlines(tsv,chomp:true).map{|line|line.split("\t")}
raise unless slots.size==943
def scan(dir)
  found={}
  Dir[dir+"/**/*.rbs"].each do |file|
    src=File.read(file)
    next unless src.include?("::_Record")
    decls=RBS::Parser.parse_signature(src).last
    decls.grep(RBS::AST::Declarations::Interface).each do |iface|
      name=iface.name.to_s
      next unless name.end_with?("::_Record")
      owner=name.delete_suffix("::_Record")
      next unless decls.any?{|d|d.is_a?(RBS::AST::Declarations::Class) && d.name.to_s==owner &&
        d.members.any?{|m|m.is_a?(RBS::AST::Members::Include) && m.name.to_s==name}}
      iface.members.grep(RBS::AST::Members::MethodDefinition).each do |m|
        next unless m.kind==:instance && m.overloads.one?
        f=m.overloads.first.method_type.type
        next unless f.is_a?(RBS::Types::Function)
        types={"result"=>f.return_type}
        (f.required_positionals+f.optional_positionals+f.trailing_positionals).each{|p|types["param:"+p.name.to_s]=p.type if p.name}
        f.required_keywords.merge(f.optional_keywords).each{|k,p|types["param:"+k.to_s]=p.type}
        types.each do |slot,t|
          next if %w[untyped void].include?(t.to_s)
          key=[owner,"false",m.name.to_s,slot]
          raise if found.key?(key)
          found[key]=t.to_s
        end
      end
    end
  end
  found
end
base=scan(original)
now=scan(current)
matches=slots.filter_map do |row|
  k=row.take(4)
  [k,base[k],now[k]] if row.last=="untyped" && now.key?(k)
end
File.write(out,JSON.pretty_generate(matches))
p [slots.count{|r|r.last=="untyped"},matches.size,matches.count{|_,a,b|a==b},matches.group_by{|k,_,_|k.first}.transform_values(&:size)]
