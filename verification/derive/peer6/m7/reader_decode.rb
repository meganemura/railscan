require "rbs"
require "json"
dir=ARGV.fetch(0)
21.times do |i|
  src=File.read("#{dir}/roots#{i}.rbs")
  _,directives,decls=RBS::Parser.parse_signature(src)
  raise unless directives.empty?
  rows=decls.flat_map do |d|
    raise unless RBS::AST::Declarations::Class===d && !d.super_class && d.type_params.empty?
    d.members.map do |m|
      raise unless RBS::AST::Members::MethodDefinition===m && m.overloads.one? && m.kind==:instance && !m.visibility
      t=m.overloads.first.method_type
      raise unless t.type_params.empty? && !t.block && t.to_s.start_with?("() -> ")
      r=t.type.return_type
      tags=(RBS::Types::Union===r ? r.types : [r]).map(&:to_s)
      {owner:d.name.to_s,name:m.name.to_s,tags:tags}
    end
  end
  raise unless rows.map{|r|r.values_at(:owner,:name)}.uniq.size==rows.size
  File.write("#{dir}/decoded#{i}.json",JSON.generate(rows))
end
