require_relative "forward_catalog"
app,rbs=ARGV
source=pin("#{app}/app/models/short_id.rb","ee84955c6c8cb0496c3ec1b8328a8f12d59bc1aff57afd05b2ea61c1d1ce22bb")
decls=RBS::Parser.parse_signature(pin(rbs,"bfeadf5ec61f4a3844228b20043979b64c9ac801cff5c0c1385e6cb1148ab3f2")).last
{"::ShortId"=>{generate:"::String",candidate_id:"::ShortId::CandidateId"},
 "::ShortId::CandidateId"=>{valid?:"bool",to_s:"::String",generate_id:"::String"}}.each do |owner,methods|
  members=decls.select{|d|d.name.to_s==owner}.flat_map(&:members).grep(RBS::AST::Members::MethodDefinition)
  methods.each do |name,type|
    rows=members.select{|m|m.kind==:instance && m.name==name}
    raise unless rows.one? && !rows.first.overloading? && rows.first.overloads.map{|o|o.method_type.to_s}==["() -> #{type}"]
  end
end
module Utils
  def self.random_str(n) = "X"*n
end
raise if defined?(ShortId)
eval(source,TOPLEVEL_BINDING,"short_id.rb")
def run(failures,change)
  model=Class.new
  current=nil
  model.define_singleton_method(:exists?) do |short_id:|
    raise unless short_id=="xxxxxx"
    collision=failures>0
    failures-=1
    current.id=42 if change==:all || (change==:losers && collision)
    current.id="other" if change==:string
    collision
  end
  generator=ShortId.new(model)
  # Expose the candidate to the test double for interference controls.
  original=generator.method(:candidate_id)
  generator.define_singleton_method(:candidate_id) { current=original.call }
  generator.generate
rescue RuntimeError => e
  raise unless e.message=="too many hash collisions"
  :raised
end
(0..10).each do |n|
  {none:"xxxxxx",losers:"xxxxxx",string:"other",all:42}.each do |change,expected|
    raise unless run(n,change)==(n==10 ? :raised : expected)
  end
end
puts "5 declarations, 44 isolated cases"
