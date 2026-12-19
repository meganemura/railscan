require "json"
require "digest"
require "rbs"
dir=ARGV.fetch(0)
def pin(file,sha)
  raw=File.read(file)
  raise file unless Digest::SHA256.hexdigest(raw)==sha
  raw
end
fields=JSON.parse(pin("#{dir}/fields.json","0cc693ec87d17e3b8c88e3d4d87ac9f5b93378439829e469a56857c2275e282e")).select{|r|r["macro"]=="attr_accessor"}
raw=pin("#{dir}/search_extended.rbs","868b3e8cc604c4b10568cdee89b96cabd8169527bf5f2cc73575dfe06a6ecd44")
def index(raw)
  RBS::Parser.parse_signature(raw).last.flat_map do |c|
    c.members.map do |m|
      raise unless m.kind==:instance && !m.overloads.empty?
      [[c.name.to_s,m.name.to_s],m.overloads.map(&:method_type)]
    end
  end
end
base=index(raw).to_h
rows=fields.filter_map do |f|
  owner,name=f.values_at("owner","name")
  pin("verification/targets/lobsters/"+f.fetch("path"),f.fetch("sha"))
  mt=base[[owner,name]] or next
  raise if base.key?([owner,name+"="])
  raise unless mt.one?
  ty=mt.first.type.return_type.to_s
  {owner:,name:,ty:,origin:f}
end
raise unless fields.size==21 && rows.size==18
out=raw+rows.map{|r|"class #{r[:owner]}\n  def #{r[:name]}=: [X < (#{r[:ty]})] (X) -> X\nend\n"}.join
file="#{dir}/bounded.rbs"
File.write(file,out)
parsed=index(File.read(file))
raise unless parsed.take(68).map{|k,t|[k,t.map(&:to_s)]}==base.map{|k,t|[k,t.map(&:to_s)]} && parsed.map(&:first).uniq.size==86
writes=parsed.drop(68).map do |(owner,name),mt|
  raise unless mt.one?
  mt=mt.first
  t=mt.type
  x=mt.type_params.first
  raise name unless mt.type_params.length==1 && x.name==:X && t.required_positionals.size==1 &&
    [t.required_positionals.first.type,t.return_type].all?{|z|z.is_a?(RBS::Types::Variable)&&z.name==:X}
  ty=x.upper_bound_type.to_s
  raise name unless mt.to_s==RBS::Parser.parse_method_type("[X < (#{ty})] (X) -> X").to_s
  {owner:,name:,ty:}
end
File.write("#{dir}/bounded.json",JSON.generate({rows:,writes:}))
