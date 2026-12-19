require "rbs"
require "json"
dir=ARGV.first
def declarations(path)
  RBS::Parser.parse_signature(File.read(path)).last.flat_map do |d|
    d.members.filter_map do |m|
      next unless RBS::AST::Members::MethodDefinition===m && m.kind==:instance
      [[d.name.to_s,m.name.to_s],m]
    end
  end
end
pairs=declarations("#{dir}/attributes.rbs")
members=pairs.to_h
raise unless pairs.size==22 && members.size==22
fields=JSON.load_file("#{dir}/attributes.json")
types={"boolean"=>"bool","integer"=>"::Integer","string"=>"::String"}
fields.each do |f|
  owner,k=f.values_at("owner","field")
  read=members.fetch([owner,k])
  write=members.fetch([owner,k+"="])
  raise if read.visibility || write.visibility
  raise unless read.overloads.map{|o|o.method_type.to_s}==["() -> (#{types.fetch(f["kind"])} | nil)"]
  raise unless write.overloads.map{|o|o.method_type.to_s}==%w[nil bool ::Integer ::String].map{|t|"(#{t}) -> #{t}"}
end
def tag(v)
  case v
  when Integer then "::Integer"
  when String then "::String"
  when TrueClass,FalseClass then "bool"
  when nil then "nil"
  else raise v.inspect
  end
end
seen=Hash.new(0)
rows=JSON.load_file("#{dir}/probe_attributes.json")
rows.each do |r|
  owner,k=r.values_at("owner","field")
  read=members.fetch([owner,k]).overloads.first.method_type.type.return_type
  raise unless read.types.map(&:to_s).include?(tag(r.fetch("output")))
  choices=members.fetch([owner,k+"="]).overloads.select{|o|o.method_type.type.required_positionals.first.type.to_s==tag(r.fetch("input"))}
  raise unless choices.one? && choices.first.method_type.type.return_type.to_s==tag(r.fetch("writer"))
  seen[[owner,k,tag(r.fetch("input"))]]+=1
end
raise unless seen.size==44 && rows.size==165
paths=["#{dir}/roots20.rbs","#{dir}/search.rbs",*ARGV.drop(1)]
paths.each{|path|raise path unless (declarations(path).map(&:first)&members.keys).empty?}
p [members.size,seen.size,rows.size,rows.count{|r|r["output"]!=r["writer"]}]
