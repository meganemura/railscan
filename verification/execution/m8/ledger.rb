require "json"
require "prism"
require "set"
require "digest"
require_relative "src/signatures"
require_relative "src/registry"
BASE=ENV.fetch("DATA","/workspace/ruby-semantics/tmp")
SHA=File.read("HEAD").strip
def tree(n,&block)
  return unless n
  yield n
  n.compact_child_nodes.each { |ch| tree(ch,&block) }
end
def scan(app,table,schema,total)
  slots=File.readlines("#{BASE}/#{table}",chomp:true).drop(1).map { _1.split("\t") }
  raise unless slots.size==total
  typed=slots.reject { |r| %w[untyped -].include?(r[4]) }
  by=typed.group_by { |o,s,n,*| [o.delete_prefix("::"),s,n] }
  ids=JSON.parse(File.read("#{BASE}/kw2/#{app}/rows.json")).group_by { |r| [r["file"],r["line"],r["name"]] }
  counts=Hash.new { |h,k| h[k]=[0,Set.new] }
  cols=Set["id","created_at","updated_at"]
  tree(Prism.parse_file("#{BASE}/#{schema}").value) do |n|
    next unless Prism::CallNode===n && Prism::LocalVariableReadNode===n.receiver
    a=n.arguments&.arguments&.first
    cols << a.unescaped if a.respond_to?(:unescaped)
  end
  ass=Hash.new { |h,k| h[k]=Set.new }
  calls=[]
  walk=lambda do |n,f,inside|
    if Prism::DefNode===n
      found=ids[[f,n.location.start_line,n.name.to_s]] || []
      inside=found.flat_map { |r| by.fetch([r["owner"].to_s.delete_prefix("::"),r["singleton"].to_s,r["name"]],[]) }
    end
    mark=lambda do |key|
      c=counts[key]; c[0]+=1
      inside.each { |row| c[1]<<row[0,4] }
    end
    case n
    when Prism::CallNode
      mark.call("@splat") if n.arguments&.arguments&.any? { |a| Prism::KeywordHashNode===a && a.elements.any? { |e| Prism::AssocSplatNode===e } }
      mark.call("@pass") if Prism::BlockArgumentNode===n.block
      mark.call("@halt") if !n.receiver && [:raise,:fail].include?(n.name)
      name=n.name.to_s
      mark.call(name)
      mark.call("@current") if name.match?(/\Acurrent_\w+\z/)
      mark.call("@signedin") if name.match?(/\A\w+_signed_in\?\z/)
      mark.call("@authenticate") if name.match?(/\Aauthenticate_\w+!\z/)

      calls << [name,inside]
      mark.call("@call")
      mark.call("@route") if name.end_with?("_path","_url")
      mark.call("@write") if n.attribute_write?
      mark.call("@params") if %w[send try __send__ public_send method public_method instance_method].include?(name)
      if %w[belongs_to has_one has_many has_and_belongs_to_many].include?(name)
        a=n.arguments&.arguments&.first
        if a.respond_to?(:unescaped)
          ass[name]<<a.unescaped
          mark.call("@poly") if n.slice.match?(/polymorphic:\s*true/)
        end
      end
    when Prism::InstanceVariableReadNode then mark.call("@read")
    when Prism::DefNode then mark.call("@def")
    when Prism::ReturnNode then mark.call("@return")
    when Prism::IfNode,Prism::UnlessNode then mark.call("@branch")
    when Prism::LocalVariableWriteNode,Prism::LocalVariableOperatorWriteNode then mark.call("@local")
    when Prism::ClassNode,Prism::ModuleNode then mark.call("@owner")
    when Prism::KeywordHashNode then mark.call("@kw")
    when Prism::SuperNode,Prism::ForwardingSuperNode then mark.call("@super")
    end
    mark.call("@ivar") if n.type.to_s.match?(/instance_variable_.*(write|target)/)
    n.compact_child_nodes.each { |ch| walk.call(ch,f,inside) }
  end
  files=Dir.glob("#{BASE}/#{app}/app/**/*.rb").sort
  files.each do |file|
    result=Prism.parse_file(file);raise file unless result.success?
    walk.call(result.value,file.delete_prefix("#{BASE}/#{app}/"),[])
  end
  puts [app,files.size,counts["@def"][0],total,typed.size,counts["@def"][1].size].join(" ")
  {"ATTRIBUTE"=>cols,"SINGULAR"=>ass["belongs_to"]|ass["has_one"],"BELONGS_TO"=>ass["belongs_to"],"COLLECTION"=>ass["has_many"]|ass["has_and_belongs_to_many"]}.each do |kind,fields|
    Sigfactory::Signatures.const_get("#{kind}_METHODS").each do |pat,_|
      fields.each do |field|
        a=counts[pat % field]; b=counts["#{kind}.#{pat}"]
        b[0]+=a[0];b[1].merge(a[1])
      end
    end
  end
  counts
end
data=[scan("lb","tables/s5.tsv","schema.rb",1353),scan("wb","base943.tsv","wb-schema.rb",943)]
rows=[]
register=lambda do |id,file,needle,keys,domain,premise,typ|
  line=File.readlines("src/#{file}").index { |s| s.include?(needle) }
  line=File.readlines("src/contracts.json").each_index.select { |j| @json_src[j].start_with?("      \"name\": ") }.fetch(id.split(".")[1].to_i-1) if file=="contracts.json"
  raise "#{file} #{needle}" unless line
  hits=data.map do |c|
    matches=keys.split(",").map { |k| c[k] }
    slots=matches.flat_map { _1.last.to_a }.uniq
    slots.select! { _1[3]=="return" } if id.start_with?("Results.")
    slots.reject! { _1[3]=="return" } if id.start_with?("Parameters.")
    [matches.sum(&:first),slots.size]

  end
  rows << [id,"#{file}:#{line+1}",keys,domain,premise,typ,*hits.flatten,hits.sum(&:last)]
end
File.foreach("families.psv",chomp:true) do |l|
  next if l.empty?
  id,file,needle,keys,domain,premise,typ=l.split("|")
  register.call(id,file+".rb",needle,keys,domain,premise,typ)
end
reg=Sigfactory::Registry
(reg::METHODS+reg::RELATION_READS).uniq.each do |e|
  k=e.name
  needle=File.read("src/registry.rb").include?('entry("'+k+'"') ? 'entry("'+k+'"' : k
  pre=case k
  when "minimum","maximum","count","size","average","calculate","sum" then "no hidden grouping, projection and cast match"
  when "create","find_or_create_by","new","build","find_or_initialize_by" then "failed save and unsaved reads admitted"
  when "update!","update","toggle!","increment!","decrement!" then "callback, abort and joined rollback exits included"
  when "select","find","first","last","take" then "block and arity distinguish scalar, collection and relation"
  else "receiver, argument form, adapter and overload match"
  end
  register.call("Registry.#{k}","registry.rb",needle,k,"dispatch",pre,"#{e.kind}/#{e.returns} #{e.receivers.join(',')}")
end
%w[ATTRIBUTE SINGULAR BELONGS_TO COLLECTION].each do |kind|
  Sigfactory::Signatures.const_get("#{kind}_METHODS").each do |pat,t|
    register.call("#{kind}.#{pat}","signatures.rb","#{kind}_METHODS =", "#{kind}.#{pat}",kind=="ATTRIBUTE" ? "state" : "dispatch",kind=="ATTRIBUTE" ? "column loaded, nullability and cast stable across writes" : "generated target, nil and rollback paths, actual dispatch",t)
  end
end
@json_src=File.readlines("src/contracts.json")
json=JSON.parse(File.read("src/contracts.json"))
json.fetch("contracts").each_with_index do |c,i|
  name=c.fetch("name")
  keys=c["typed"].map { _1["name"] }.compact
  keys << name.split("#").last.split(" through ").first if keys.empty? && name.include?("#")
  keys=keys.flat_map do |k|
    case k
    when "%{scope}_signed_in?" then "@signedin"
    when "current_%{scope}" then "@current"
    when "authenticate_%{scope}!" then "@authenticate"
    when /\A%\{strategy\}/ then %w[build build_stubbed create].map { |v| k.sub("%{strategy}",v) }
    else k
    end
  end

  pre=c["premises"].map { _1["key"] }.join(",")
  t=c["typed"].map { _1["type"] }.join(";")
  t=c.keys.select { |k| Array===c[k] && !c[k].empty? && k!="premises" }.join(",") if t.empty?
  register.call("Contract.#{i+1}.#{name}","contracts.json",JSON.generate(name),keys.empty? ? "@unknown" : keys.uniq.join(","),"dispatch","reviewed bodies + receiver chain + runtime configuration: "+pre,t)
end
raise unless rows.map(&:first).uniq.size==rows.size
rows.sort_by! { |r| [-r.last,r.first] }
File.open("ledger.tsv","w") do |f|
  f.puts %w[rule source candidates domain premise output LB_exposed LB_typed_context WB_exposed WB_typed_context weight theorem counterexample evidence rev].join("\t")
  rows.each do |r|
    id=r[0]; key=r[2]
    witness=case id
    when "Overloads" then "empty_keywords"
    when "enum.bang","Registry.update!" then "rollback"
    when "Registry.minimum","Registry.maximum","Registry.count" then "grouped"
    when /controller_renders:/ then "render_override"
    end
    r[6,4]=["NA"]*4 if key=="@unknown" || key.include?("%{")
    r[10]="NA" if r[6]=="NA"
    f.puts [*r,"no",witness ? "yes" : "unknown",witness||"not established",SHA].map { |x| x.to_s.gsub(/[\t\n]/," ") }.join("\t")
  end
end
