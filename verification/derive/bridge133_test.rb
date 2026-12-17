# frozen_string_literal: true
require_relative "bridge133"
require File.realpath(ARGV.fetch(0))
rows = Bridge133.inventory(ARGV.fetch(1))
facts = {"namespaces"=>rows.group_by { _1[:key].first }.map do |owner,rs|
  {"name"=>owner.delete_prefix("::"),"defined_methods"=>rs.map do |r|
    {"name"=>r[:key].last,"singleton"=>r[:key][1]=="singleton","parameters"=>r[:signature]}
  end}
end}
results = {"methods"=>[],"parameters"=>[]}
a = Bridge133.build(rows,facts,results,{})
p a.except(:source,:methods)
raise unless a[:proposed]==133 && a[:static]==1143 && a[:unmatched_proposed]>=2
k = ["::Search",false,"per_page"]
m = {"owner"=>k.first,"singleton"=>false,"name"=>k.last,"type"=>"::Integer"}
results["methods"] << m
r = rows.find { _1[:key]==["::Search","instance","per_page"] }
locations = {JSON.generate(k)=>[r[:path],r[:site].first,r[:sha]]}
b = Bridge133.build(rows,facts,results,locations)
raise unless b[:comparison]["same_spelling"]==1 && b[:bindings]["matched"]==1
locations.values.first[1] += 1
m["type"]="::String"
c = Bridge133.build(rows,facts,results,locations)
raise unless c[:comparison]["different_type_or_spelling"]==1 && c[:bindings]["location_changed"]==1
results["methods"] << m.dup
raise unless Bridge133.build(rows,facts,results,locations)[:comparison]["duplicate_decision"]==1

require_relative "stage133"
catalog = JSON.parse(File.read("#{__dir__}/catalog133.json"))
a[:methods].each do |m|
  m[:binding] = "matched"
  m[:visibility] = catalog.dig(m[:fields].first[:index].to_s,1)
end
input = Stage133.prepare(a,[])
p [:synthetic_conditional,Stage133.run(input).size]
raise unless Stage133.run(input.merge(withdrawn:["dispatch"])).empty?
g = input[:groups].find { _1[:key] == ["::Keystore",true,"value_for"] }
raise unless g[:matched]
before = Stage133.run(input)
raise if before.include?(977)
raise unless input[:groups].find { _1[:slots].any? { |s| s[:index] == 977 } }[:held].include?("withdrawn_pathname_join")
g[:slots].first[:prior] = "::Object"
after = Stage133.run(input)
raise unless before-after == g[:slots].map { _1[:index] }
g[:slots].first[:prior] = g[:slots].first[:proposed]
raise unless before-Stage133.run(input) == [g[:slots].first[:index]]
raise if (Stage133.run(input.merge(withdrawn:["schema"])) & g[:slots].map { _1[:index] }).any?

# The peer report must match every upstream row before any candidate is used.
join = JSON.parse(JSON.generate(a))
join.fetch("methods").each { |m| m["fields"].each { _1.merge!("stage"=>"same","stage_type"=>nil) } }
target = join["methods"].find { _1["key"] == ["::Keystore",true,"value_for"] }["fields"].first
target.merge!("stage"=>"conditional","stage_type"=>target.fetch("proposal"))
clean = Marshal.dump(a)
raise unless Stage133.absorb(a,join) == {"overlap"=>1}
raise unless before-Stage133.run(Stage133.prepare(a,[])) == [target["index"]]
target["stage_type"] = "::String"
a = Marshal.load(clean)
raise unless Stage133.absorb(a,join) == {"conflict"=>1}
raise unless before-Stage133.run(Stage133.prepare(a,[])) == g[:slots].map { _1[:index] }
target["index"] += 1
a = Marshal.load(clean)
begin
  Stage133.absorb(a,join)
  raise "accepted stale join"
rescue RuntimeError => e
  raise unless e.message == "base mismatch"
end

if ARGV[2]
  require File.realpath(ARGV[2])
  a = Marshal.load(clean)
  key = ["::Keystore",true,"value_for"]
  row = rows.find { _1[:key] == ["::Keystore","singleton","value_for"] }
  k = a[:methods].find { _1[:key] == key }
  k[:location] = [row[:path],row[:site].first,row[:sha]]
  k[:fields].each { |f| a[:source][f[:index]][:match][3] = "matched" }
  base = JSON.parse(JSON.generate(a))
  label = ["return",key.first,"singleton",key.last,row[:path],row[:site],1]
  lexical = {"rows"=>[{"owner"=>key.first,"name"=>key.last,"singleton"=>true,"path"=>row[:path],
    "sha"=>row[:sha],"site"=>row[:site],"params"=>[{"name"=>"key","index"=>0}]}]}
  pos = {"return"=>{"rows"=>[[label,"gained",["::Integer?"]]]},"arg"=>{"rows"=>[]},"ivar"=>{}}
  linked = JSON.parse(JSON.generate(CombinedJoin.link(base,lexical,pos)))
  raise unless Stage133.absorb(a,linked) == {"overlap"=>1}
  raise unless before-Stage133.run(Stage133.prepare(a,[])) == [k[:fields].first[:index]]
  puts "peer join ok"
end

if ARGV[3]
  manifest = Dispatch133.read_manifest(ARGV[3])
  map = Dispatch133.compare(rows,manifest)
  raise unless map.map { _1[:label] }.tally ==
    {"neither"=>194,"third_only"=>15,"fourth_only"=>36,"same_result"=>12,"different_result"=>5}
  census = rows.select { _1[:path].start_with?("app/controllers/") }.zip(map).map do |r,h|
    n = r[:node]
    args = (n.parameters&.compact_child_nodes || []).map { [_1.type,_1.location.start_offset,_1.name] }
    {path:r[:path],byte:n.name_loc.start_offset,owner:r[:key].first,name:n.name,kind:r[:key][1],
     sha:r[:sha],line:n.location.start_line,def_byte:n.location.start_offset,arguments:args,
     dependencies:h[:dependencies],proposed:h[:type],status:h[:type] ? "added" : "no_proposal"}
  end
  d = JSON.parse(JSON.generate({rows:census,blocked:[],mode:"conditional",totals:census.map { _1[:status] }.tally}))
  report = Dispatch133.compare(rows,manifest,d)
  composed = Dispatch133.attach(Stage133.prepare(Marshal.load(clean),[]),report)
  ids = Stage133.run(composed)
  raise unless (ids & composed[:reserved]).empty? && (ids-before).empty? && composed[:reserved].size == 53
  p [:synthetic_after_reservation,ids.size,before-ids]
  d["blocked"] << "permission"
  begin
    Dispatch133.compare(rows,manifest,d)
    raise "accepted revoked"
  rescue RuntimeError => e
    raise unless e.message == "invalid dispatch"
  end
  d["blocked"].clear
  d["rows"].first["def_byte"] += 1
  begin
    Dispatch133.compare(rows,manifest,d)
    raise "accepted stale"
  rescue RuntimeError => e
    raise unless e.message == "site changed"
  end
end

if ARGV[4]
  require_relative "project133"
  [Stage133.prepare(Marshal.load(clean),[]),composed,Stage133.prepare(Marshal.load(clean),["dispatch"])].each do |sample|
    ids = Stage133.run(sample)
    rbs,stats = Project133.render(sample,ids,ARGV[4])
    raise unless stats[:slots].sort == (ids - stats[:partial]).sort && stats[:partial] == (sample.equal?(composed) ? [248,268] : [])
    raise unless ids.empty? ? rbs.empty? : rbs.include?("{ () -> ::Array[::String | ::Integer] }")
    if ARGV[5] && sample.equal?(composed)
      Dir.mkdir(ARGV[5])
      File.write("#{ARGV[5]}/input.json",JSON.generate(sample))
      File.write("#{ARGV[5]}/summary.json",JSON.generate({conditional:ids,synthetic:true,verified:[]}))
    end
    p stats.except(:slots,:signatures).merge(slots:stats[:slots].size)
  end
end

if ARGV[4]
  require_relative "merge_scope133"
  Dir.mktmpdir do |dir|
    manifest["results"].select { _1[3]=="paginate" }.each do |a|
      File.write("#{dir}/#{a[4]}","class #{a[2]}\n  #{a[5]}\nend\n")
    end
    ids = Stage133.run(composed)
    text,details = MergeScope133.supplement(composed,ids,ARGV[4],dir)
    raise unless details.map { _1.values_at(:index,:status) } == [[248,"conditional"],[268,"preserve_existing"]]
    raise unless text.include?("(::_StoryPageScope scope) ?{ (?) -> untyped } -> [::Array[::Story], bool]")
    file = "#{dir}/stories_controller.rbs"
    File.write(file,File.read(file).sub("::Story","::Topic"))
    begin
      MergeScope133.supplement(composed,ids,ARGV[4],dir)
      raise "changed return"
    rescue RuntimeError => e
      raise unless e.message == "return drift"
    end
    puts "scope ok"
  end
end
