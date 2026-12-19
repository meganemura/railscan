require_relative "bridge133"
require "open3"
root,prior,out,*cut = ARGV
raise unless Bridge133.sha("#{prior}/actual.json")=="affa42a92811860a7af0ef9cce4ff73b7abcc5c067dfe6c7cfd3b5430d95ffbd"
raise unless Bridge133.sha("#{prior}/candidate.rbs")=="6a6fec05c19850e86cad0df60aa427295e660da265f432d04b800c85129eda2e"
a = JSON.parse(File.read("#{prior}/actual.json"))
rows = Bridge133.inventory(root)
raise unless rows.flat_map { _1[:slots].map { |s| s[:id] } } == a.map(&:first)
raise unless Bridge133.sha("#{root}/db/schema.rb")=="4b7a50b5b1f216a145c273d7cbf39af39633a731f27b4f11c92ec525d1791b10"
def returns(n)
  return [] unless n
  raise n.slice if %i[def_node lambda_node break_node rescue_node ensure_node].include?(n.type)
  own = Prism::ReturnNode === n ? [n.arguments&.arguments&.fetch(0)] : []
  own + n.compact_child_nodes.flat_map { returns(_1) }
end
def tail(n)
  case n
  when Prism::StatementsNode then tail(n.body.last)
  when Prism::IfNode then tail(n.statements)+tail(n.subsequent)
  when Prism::ElseNode then tail(n.statements)
  when Prism::ReturnNode then []
  else [n]
  end
end
def leaf(n)
  kind,law = case n
  when Prism::TrueNode then %w[yes literal]
  when Prism::FalseNode then %w[no literal]
  when nil, Prism::NilNode then %w[absent literal]
  when Prism::CallNode
    case n.name
    when :is_moderator?
      raise unless n.slice=="user&.is_moderator?"
      %w[safePredicate moderator]
    when :inbox_mentions?
      raise unless n.slice=="user.inbox_mentions?"
      %w[predicate settings]
    when :!, :>=, :<=, :<, :after?
      raise if n.safe_navigation?
      %w[predicate comparison]
    else raise n.slice
    end
  else raise n.slice
  end
  {kind:kind,law:law,source:n&.slice,offset:n&.location&.start_offset}
end
laws = {
  "literal"=>"Ruby literal or implicit nil",
  "comparison"=>"ordinary numeric/time comparisons and logical negation return boolean",
  "settings"=>"User boolean setting predicate returns boolean",
  "moderator"=>"User boolean column predicate; nil receiver skips call",
  "calls"=>"compatible caller input and normal Rails dispatch, no body substitution",
  "paths"=>"all nonlocal returns target method, ordinary block completion and no unmodeled exits",
  "flag"=>"Comment and Story flaggable contracts available"
}
raise unless (cut-laws.keys).empty?
plans = [515,519,521,524,790,901,918,920,931,963,1005,1056,1074,1106].map do |id|
  r = rows.find { _1[:slots].last[:index]==id }
  body = r[:node].body
  exits = (returns(body)+tail(body)).map { leaf(_1) }
  args = case id
  when 790 then []
  when 1056 then ["::Story | ::Comment"]
  when 1074,1106 then ["::User"]
  else ["::User | nil"]
  end
  raise unless r[:signature].map(&:first)==["req"]*args.size
  deps = (%w[calls paths]+exits.map { _1[:law] }).uniq
  deps << "flag" if id==1056
  {id:id,exits:exits,args:args,deps:deps}
end
Dir.mkdir(out)
file = "#{out}/leaves.json"
File.write(file,JSON.generate(plans.map { |p| p[:exits].map { _1[:kind] } }))
rule = "#{__dir__}/PredicateExit.lean"
log,ok = Open3.capture2e("lean","--run",rule,file)
raise log unless ok.success?
types = log.lines.map(&:strip).grep(/\Abool( \| nil)?\z/)
raise log unless types.size==plans.size
text = File.read("#{prior}/candidate.rbs")
plans.zip(types).each do |p,ty|
  r = rows.find { _1[:slots].last[:index]==p[:id] }
  owner,side,name = r[:key]
  raise unless side=="instance"
  p[:depends_on]=p[:id]==1056 ? [519,918] : []
  next unless (p[:deps]&cut).empty? && p[:depends_on].all? { a[_1].last }
  r[:slots].zip(p[:args]+[ty]).each do |s,t|
    raise if a[s[:index]].last
    a[s[:index]][1]=t
  end
  text << "class #{owner}\n  def #{name}: (#{p[:args].join(", ")}) -> (#{ty})\nend\n"
  p[:result]=ty
end
File.write("#{out}/actual.json",JSON.generate(a))
File.write("#{out}/candidate.rbs",text)
File.write("#{out}/exit.json",JSON.pretty_generate({plans:plans,laws:laws,rule:Bridge133.sha(rule),log:log,cut:cut,verified:[]}))
p a.count(&:last)
