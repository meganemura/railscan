require_relative "forward_catalog"
out=ARGV.fetch(0)
def arms(code)
  list=RBS::Parser.parse_signature(code).last.flat_map do |d|
    next [] unless d.name.to_s=="::Vote"
    d.members.grep(RBS::AST::Members::MethodDefinition).select { |m| m.kind==:singleton && m.name==:on }
  end
  raise unless list.one? && list.first.visibility.nil?
  list.first.overloads.map do |o|
    a=o.method_type
    t=a.type
    raise if a.block || !a.type_params.empty? || t.rest_positionals || t.rest_keywords
    raise unless [t.required_positionals,t.optional_positionals,t.trailing_positionals].all?(&:empty?)
    req=t.required_keywords.transform_values { |x| x.type.to_s }
    opt=t.optional_keywords.transform_values { |x| x.type.to_s }
    raise unless req.delete(:vote)=="::Integer" && req.delete(:user)=="::User" &&
      opt.delete(:reason)=="::String | nil" && (req.keys & opt.keys).empty? &&
      (req.keys+opt.keys).sort==%i[comment story update_counters]
    args={}
    {update_counters: :enabled,comment: :comment,story: :story}.each do |k,field|
      input=req[k] || opt.fetch(k)
      both=k==:update_counters ? "bool" : "::#{k.capitalize} | nil"
      only=k==:update_counters ? "true" : "::#{k.capitalize}"
      missing=k==:update_counters ? "false" : "nil"
      args[field]=(opt.key?(k) ? [nil] : [])+{both=>[false,true],only=>[true],missing=>[false]}.fetch(input)
    end
    args.merge(result:t.return_type.to_s.split(" | "))
  end
end
code=File.read("#{out}/candidate.rbs")
rows=arms(code)
def edit(src,old,new)
  raise unless src.include?(old)
  src.sub(old,new)
end
tests=[rows,rows.drop(1),rows.reverse,rows+rows.last(1)]
rows.each_index do |i|
  tests << rows.each_with_index.map { |r,j| i==j ? r.merge(result:["::String"]) : r }
end
pos=code.index("  def self.on: (vote:")
raise unless pos
target=code[pos..]
[["update_counters: false","?update_counters: bool"],
 ["comment: ::Comment,","comment: (::Comment | nil),"],
 ["?comment: nil","?comment: (::Comment | nil)"],
 ["?story: nil","?story: (::Story | nil)"]].each do |a,b|
  tests << arms(code[0...pos]+edit(target,a,b))
end
path="#{out}/readback.json"
File.write(path,JSON.generate(tests))
log,status=Open3.capture2e({"LEAN_PATH"=>out},"lean","--run","#{__dir__}/VoteReadback.lean",path)
puts log
raise unless status.success? && JSON.parse(log.lines.last)==[true]+[false]*(tests.size-1)
