# frozen_string_literal: true
require_relative "bridge133"
require "open3"
root,prior,out,*cut = ARGV
raise unless Bridge133.sha("#{prior}/actual.json") == "fac2f6eab4e388cf218a28b1ebddf2a91ef6a89ebb4120f90cd67d7341cdc491"
raise unless Bridge133.sha("#{prior}/candidate.rbs") == "734aef5578d1408d145deb3f14462196871a6c9e767c85a32468739fb718926a"
a = JSON.parse(File.read("#{prior}/actual.json"))
rows = Bridge133.inventory(root)
raise unless rows.flat_map { _1[:slots].map { |s| s[:id] } } == a.map(&:first)
defs = rows.to_h { [_1[:slots].last[:index],_1] }
search = File.read("#{root}/app/models/search.rb")
controller = File.read("#{root}/app/controllers/search_controller.rb")
raise unless controller.scan(/Search\.new\(.*$/) == ["Search.new(search_params, @user)","Search.new({results_count: 0}, nil)"] &&
  controller.include?("params.permit(:q, :what, :order, :page, :authenticity_token)")
writes = []
Prism.parse(search).value.breadth_first_search do |n|
  if Prism::InstanceVariableWriteNode === n && n.name == :@results_count
    writes << [n.location.start_line,n.slice]
  end
  false
end
raise unless writes.sort.map(&:first) == [40,47,202,204,308] &&
  search.include?("@results_count = @results_count.count if @results_count.is_a? Hash")
# Record every receiver read before the story count, including uses nested
# in blocks and safeguards. Treat any unclassified read as an escape.
uses = []
visit = lambda do |n,parent|
  if n.location.start_line < 308 && n.respond_to?(:name) && n.name == :query
    if Prism::LocalVariableWriteNode === n
      raise unless n.location.start_line == 226 && n.value.slice == "Topic.base(@searcher)"
    else
      raise unless Prism::LocalVariableReadNode === n && Prism::CallNode === parent && parent.receiver == n
      kind = {merge!:"mergeFlat",joins!:"keep"}.fetch(parent.name,"escape")
      uses << [n.location.start_line,kind,parent.slice]
    end
  end
  n.compact_child_nodes.each { visit.call(_1,n) }
end
visit.call(defs.fetch(842)[:node],nil)
raise unless uses.map(&:first) == [245,249,259,262,279,285]
plans = []
def plan(row,deps,ops=[])
  {key:row[:key],id:row[:slots].last[:id],index:row[:slots].last[:index],body:row[:body],
   deps:%w[count dispatch]+deps,ops:ops}
end
[597,806,1006,1107,1108].each do |i|
  r = defs.fetch(i)
  node = r[:node].body.body.fetch(0)
  memo = Prism::InstanceVariableOrWriteNode === node
  call = memo ? node.value : node
  raise unless r[:node].body.body.one? && call.name == :count && !call.block
  rel = call.receiver
  rel = rel.receiver if rel.name == :where
  deps = %w[default_flat]
  if Prism::ConstantReadNode === rel
    raise unless rel.name == :TagFilter && File.read("#{root}/#{r[:path]}").include?("t.filtered_count = counts[t.id].to_i")
    deps += %w[tag_writer group_hash integer_conversion]
  else
    raise unless File.read("#{root}/#{r[:path]}").match?(/^  has_many :#{rel.name}(?:,|$)/)
    deps << "association"
  end
  deps.concat(%w[memo_closed memo_writes]) if memo
  plans << plan(r,deps)
end
plans << plan(defs.fetch(844),%w[entry_closed permit_filter topic_base_flat story_scopes_flat topic_scope relation_merge
  merge_semantics joins_preserve normalized_hash no_reentry all_writes],uses.map { _1[1] })
Dir.mkdir(out)
file = "#{out}/count.json"
File.write(file,JSON.generate(plans))
rule = "#{__dir__}/CountState.lean"
log,ok = Open3.capture2("lean","--run",rule,file,*cut)
raise log unless ok.success?
flags = JSON.parse(log.lines.last)
raise unless flags.size == plans.size
fragment = +""
emit = lambda do |i,types,deps|
  next unless (deps & cut).empty?
  r = defs.fetch(i)
  owner,side,name = r[:key]
  raise unless r[:slots].size == types.size && r[:signature].all? { _1.first == "req" }
  decl = "class #{owner}\n  def #{side=="singleton" ? "self." : ""}#{name}: (#{types[0...-1].join(", ")}) -> (#{types.last})\nend\n"
  d = RBS::Parser.parse_signature(decl).last.first
  m = d.members.first
  f = m.overloads.first.method_type.type
  raise unless [d.name.to_s,m.kind.to_s,m.name.to_s] == r[:key] &&
    f.required_positionals.map { _1.type.to_s }+[f.return_type.to_s] == types
  r[:slots].zip(types).each do |s,t|
    raise if a[s[:index]].last
    a[s[:index]][1] = t
  end
  fragment << decl
end
plans.zip(flags).each { |p,enabled| emit.call(p[:index],["::Integer"],[]) if enabled }
view = "#{root}/app/views/stories/_form.html.erb"
raise unless Bridge133.sha(view) == "47fbbb3515e28c1012f6d5f489f6ea38231576fa233af535b4b4ac44b1fd9a95" &&
  File.read(view).include?("Tag.all_with_filtered_counts_for(@user)")
raise unless defs[845][:body] == "(what == :stories) ? Story : Comment" &&
  defs[843][:body] == "@results ||= perform!" && defs[841][:body].lines.last.strip == "query" &&
  defs[842][:body].end_with?(".for_presentation(@searcher).to_a")
raise unless defs[997][:body].include?("t.filtered_count = counts[t.id].to_i")
tail_rule = "#{__dir__}/SearchTail.lean"
tail_log,ok = Open3.capture2("lean","--run",tail_rule,*cut)
raise tail_log unless ok.success?
tails = JSON.parse(tail_log.lines.last).to_h
mapping = {"invalid"=>827,"comments"=>841,"stories"=>842,"perform"=>832,"cached"=>843,"tags"=>997}
raise unless mapping.keys == tails.keys
applied = []
tails.each do |key,(deps,values)|
  next unless values
  args,extra = case key
  when "tags" then [["::User?"],%w[form_user tag_callers]]
  when "invalid" then [["::String"],%w[invalid_callers]]
  else [[],[]]
  end
  applied << [mapping[key],deps+extra,(extra & cut).empty?]
  emit.call(mapping[key],args+[values.join(" | ")],extra)
end
emit.call(845,["singleton(::Story) | singleton(::Comment)"],%w[dispatch searched_model])
File.write("#{out}/tail.json",JSON.pretty_generate({rule:Bridge133.sha(tail_rule),log:tail_log,
  plan:mapping,form:Bridge133.sha(view),conditions:applied,callers:controller.lines.grep(/Search.new|invalid\(/)}))
stats = rows.map do |r|
  n = r[:slots].count { a[_1[:index]].last }
  n.zero? ? :none : n == r[:slots].size ? :full : :partial
end.tally
stats.merge!(derived:a.count(&:last),total:a.size,verified:[])
text = File.read("#{prior}/candidate.rbs")+fragment
RBS::Parser.parse_signature(text)
File.write("#{out}/candidate.rbs",text)
File.write("#{out}/actual.json",JSON.generate(a))
File.write("#{out}/relation.json",JSON.pretty_generate({stats:stats,cut:cut,uses:uses,writes:writes.sort,
  audit:log,rule:Bridge133.sha(rule),observations:"pd1522 28c45b4c, not used as proof"}))
p stats
