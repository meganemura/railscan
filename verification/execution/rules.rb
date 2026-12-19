require_relative "nil_sites"
lib = File.expand_path(ARGV.shift)
pins = {
  "contracts"=>"2a96ae8148206a7f43fe6af130bdc6d697d768f1c2af80c7f94c09dac19ea7df",
  "registry"=>"bd72a71405ceb36d18176292ecc38eec648de7bcd5aaeb109324fe3224977ca4",
  "results"=>"d735cf32e06337d90fa3be4ce5a51cec2843ef57291008012fbbc8d2e13b008b",
  "signatures"=>"5ae2a56289cf8ea257423691a0626e0ab24ced120b2cf8f070e3e5e7e6fd47ce"
}
pins.each { |f,h| raise f unless Digest::SHA256.file("#{lib}/#{f}.rb").hexdigest == h }
require "#{lib}/registry"


# Candidate exposures only: selector spelling is not dispatch.
def census(root, schema, expected)
  columns = NilSites.schema(schema).values
  counts = Hash.new(0)
  files = Inventory::AREAS.flat_map { |area| Dir.glob("#{root}/app/#{area}/**/*.rb") }
  raise files.size.to_s unless files.size == expected
  files.each do |path|
    tree = Prism.parse_file(path)
    raise path unless tree.success?
    NilSites.each(tree.value) do |n|
      counts["ivar"] += 1 if n.is_a?(Prism::InstanceVariableReadNode)
      counts["def"] += 1 if n.is_a?(Prism::DefNode)
      counts["minus"] += 1 if n.is_a?(Prism::CallNode) && n.name == :-
      next unless n.is_a?(Prism::CallNode)
      counts[n.name.to_s] += 1
      counts["route_call"] += 1 if n.name.to_s.end_with?("_path","_url")
      counts["ids_writer"] += 1 if n.name.to_s.end_with?("_ids=")
      counts["ids_reader"] += 1 if n.name.to_s.end_with?("_ids")
      counts["find_array"] += 1 if n.name == :find && n.arguments&.arguments&.first.is_a?(Prism::ArrayNode)
      counts["group_aggregate"] += 1 if %i[minimum maximum].include?(n.name) && n.receiver.is_a?(Prism::CallNode) && n.receiver.name == :group

      NilSites.targets(n).compact.each do |key|
        counts["nil_nn"] += 1 if columns.any? { |t| t.dig(key,:nn) }
      end
      key = n.name.to_s.delete_suffix("=")
      [true,false].each do |nn|
        if columns.any? { |t| t.dig(key,:nn) == nn }
          counts["#{nn ? 'nn' : 'opt'}_#{n.attribute_write? ? 'write' : 'read'}"] += 1
        end
      end
      if n.name == :belongs_to
        opt = n.arguments.arguments.grep(Prism::KeywordHashNode).flat_map(&:elements)
        counts[opt.any? { |a| a.is_a?(Prism::AssocNode) && NilSites.literal(a.key) == "optional" && a.value.is_a?(Prism::TrueNode) } ? "optional" : "other"] += 1
      end
    end
  end
  counts
end

lb,wb = ARGV.each_slice(2).zip([125,109]).map { |pair,num| census(*pair,num) }
puts %w[rule template location premise theorem check selector LB WB].join("\t")
row = lambda do |name,type,line,premise,lemma="characterization",test="-",site=name|
  line = "signatures.rb:#{line}" if line.is_a?(Integer)
  puts [name,type,line,premise,lemma,test,site,site == "-" ? "NA" : lb[site],site == "-" ? "NA" : wb[site]].join("\t")
end
rbs = {record:"M",record_or_nil:"M?",unsaved:"M & _Unsaved",relation:"Relation[M]",
       bool:"bool",true:"true",void:"void",untyped:"untyped",each_read:"Array[R]",one_read:"R?"}

registry = File.readlines("#{lib}/registry.rb")
Sigfactory::Registry::METHODS.each do |e|
  name = e.name
  line = registry.index { |s| s.include?('entry("' + name + '"') } + 1
  t = rbs.fetch(e.returns)
  t += " | Array[M]" if %w[first last take find].include?(name)
  t += " | M?" if name == "find"
  t += " | WhereChain" if name == "where"
  t += " | Array[M]" if name == "select"
  t += " | T(block)" if name == "sum"
  premise = case name
  when "create","find_or_create_by" then "P-SAVED"
  when "minimum","maximum" then "P-UNGROUPED"
  when "pluck","pick" then "P-CAST"
  else %i[void untyped].include?(e.returns) ? "no-result-constraint" : "P-API"
  end
  check = {"find_by!"=>"bang","where"=>"order","select"=>"partial","create"=>"failed_create",
    "find_or_create_by"=>"failed_find_create","minimum"=>"group_min","maximum"=>"group_max",
    "pluck"=>"enum_pluck","new"=>"default"}.fetch(name,%w[find find_by order take first last].include?(name) ? name : "-")
  check = name if check == "-"
  row.call(name,t,"registry.rb:#{line}",premise,premise == "P-UNGROUPED" ? "groupedMismatch" : "characterization",check)
end
row.call("nullable","R?",4138,"P-CAST","nullableColumn","nullable","opt_read")
row.call("required","R",4138,"P-SAVED","projected","dirty","nn_read")
row.call("default","R",4138,"P-SAVED","projected","default,dirty","nil_nn")
row.call("writer","(W)->W",4139,"P-WRITE","characterization","writer","nn_write")
row.call("nullable_writer","(W?)->W?",4139,"P-WRITE","characterization","nullable_writer","opt_write")
row.call("_Unsaved","R?",3940,"P-CAST","nullableColumn","required","new")
row.call("belongs_to.optional","M?",4232,"P-API","characterization","optional","optional")
row.call("belongs_to.required","held ? M : M?",4232,"P-HELD","held","required,dangling,scope,unscoped","other")
row.call("has_one","M?",4232,"P-API","characterization","destroy")
row.call("has_many","Proxy[M] & extensions",4262,"P-API","characterization","proxy")
row.call("enum","String or String?",4138,"P-ENUM","enumRead","unknown_enum")
row.call("enum_methods","bool / true / Mapping",4289,"P-API","characterization","enum","enum")
row.call("scope","Relation[M]",4362,"P-API")
row.call("delegate","T(target)","results.rb:307","P-FWD","forwarding")
row.call("attr_reader","T(ivar)","results.rb:373","P-INIT","forwarding")
row.call("helper_method","T(controller)",1853,"P-FWD","forwarding")
row.call("ViewVariables","T(ivar)",2585,"P-INIT","forwarding","-","ivar")
row.call("authenticate_user!","T(guard.reader)","contracts.rb:792+signatures.rb:2163","P-GUARD","forwarding")
row.call("attribute","R",4133,"P-CAST","characterization","override")
row.call("ignored_columns","reader absent",4133,"P-API","characterization","ignored","ignored_columns=")
File.readlines("#{lib}/signatures.rb").each_with_index do |s,i|
  if (36..82).cover?(i+1) && s =~ /\[(?:READER|"([^"]+)"), "([^"]+)"/
    pattern,type = $1,$2
    next unless pattern
    site = i < 60 ? "nn_read" : i < 78 ? "belongs_to" : "has_many"
    row.call(pattern,type,i+1,"P-API","characterization","-",site)
  elsif (4329..4336).cover?(i+1) && s =~ /define\("([^"]+)", \["([^"]+)"/
    row.call($1,$2,i+1,"P-API",$1 == "replace" ? "proxyMismatch" : "characterization",$1 == "replace" ? "replace" : "-")
  end
end
row.call("in_batches","contract-dependent",4377,"P-API")
row.call("alias_attribute","T(target)",4157,"P-FWD","forwarding")
row.call("ids","Array[K]",4270,"P-API","characterization","-","ids_reader")
row.call("ids=","Array[W] -> Array[W]",4270,"P-WRITE","writerMismatch","ids","ids_writer")
row.call("generated","contract_type(method)",4183,"P-API","characterization","-","attribute")
row.call("relation.forward","T(model method)",4430,"P-FWD","forwarding","-","scope")
row.call("association macros","void",4318,"no-result-constraint","characterization","-","belongs_to")
row.call("proxy.find(ids)","Array[M]",4498,"P-SCAN","scanMismatch","missing_array","find_array")
row.call("group.aggregate","R?",4567,"P-UNGROUPED","groupedMismatch","group_min,group_max","group_aggregate")
row.call("body.union","T(final) | T(returns)","results.rb:411+signatures.rb:3240","P-BODY","durationMismatch","duration","minus")
row.call("class.forward","T(target)","results.rb:357","P-FWD","forwarding","-","delegate")
row.call("variables","T(writes)","results.rb:634","P-INIT","characterization","-","ivar")
row.call("contract.member","member.type","contracts.rb:378+signatures.rb:3232","P-API","characterization","-","def")
row.call("contract.answered","answer.type","contracts.rb:398+signatures.rb:4371","P-API","characterization","-","def")
row.call("contract.registry","overloads",4392,"P-API","characterization","-","def")
row.call("route","String",2754,"P-API","characterization","-","route_call")
row.call("polymorphic_path","String",2767,"P-API")
# Exercise the actual product boundary with a synthetic checker result.
require "#{lib}/results"
mod = Sigfactory::Results
method = mod::Method.new("::Clock","remaining_time",false,false,false,[],nil)
%w[::BigDecimal ::ActiveSupport::Duration].each do |ty|
  found = mod::Result.new(path:"clock.rb",line:1,owner:"::Clock",name:"remaining_time",
    singleton:false,body:ty,body_text:nil,returns:[])
  raise ty unless mod.verdict(method,[found],[]).first == ty
end
