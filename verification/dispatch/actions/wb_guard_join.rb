require "json"
require "prism"
require "rbs"
require "digest"
require "fileutils"
root,full,base,out=ARGV
raise if File.exist?(out)
boot=Digest::SHA256.file(full+"/facts.json").hexdigest
raise unless boot=="b54a88c7de84149beb1087a8c0f31ea1e5f32fbe6ec2c4aba025f780e4a23f0b"
raise unless IO.popen(["git","-C",root,"rev-parse","HEAD"], &:read).strip=="45422f2d243e364d9ec69baae28eafca5f330164"
raise unless system("git","-C",root,"diff","--quiet","HEAD","--","*.rb","*.erb")
paths=IO.popen(["git","-C",root,"ls-files","-z","--","*.rb","*.erb"], &:read).split("\0")
raise unless $?.success? && !paths.empty?
hold=ENV.fetch("HOLD","").split(",")
table=File.readlines(ARGV.fetch(4),chomp:true).map{|s|s.split("\t")}
ref=JSON.parse(File.read(ARGV.fetch(5))).find{|r|r["key"]=="::Oauth::TokenDigester#digest"}.fetch("sites")
edges=[]
reports=ARGV[6,2]
raise unless reports&.size==2
indexes=reports.map do |path|
  rows=JSON.parse(File.read(path)).fetch("files").select{|f|f["kind"]=="ruby" && f["status"]=="typed"}
  rows.flat_map{|f|f.fetch("calls").map{|c|[[f["path"],*c.values_at("start","end","method_name")],c]}}.group_by(&:first)
end
paths.grep(/\.rb$/).each do |file|
  tree=Prism.parse_file(File.join(root,file))
  raise file unless tree.success?
  visit=lambda do |n,parents|
    if Prism::CallNode===n && n.name==:digest && n.receiver&.slice=="Oauth::TokenDigester"
      loc=n.location
      span=[file,{"line"=>loc.start_line,"column"=>loc.start_column},{"line"=>loc.end_line,"column"=>loc.end_column},"digest"]
      raise unless ref.include?(span)
      arg=n.arguments.arguments.fetch(0)
      method=parents.reverse.find{|p|Prism::DefNode===p}
      guarded=parents.any? do |p|
        next false unless Prism::IfNode===p && parents.include?(p.statements) && Prism::AndNode===p.predicate
        test=p.predicate.left
        test.name==:is_a? && test.receiver.slice==arg.slice && test.arguments.arguments.first.slice=="String"
      end
      writes=[]
      method.breadth_first_search do |v|
        writes<<v if Prism::LocalVariableWriteNode===v && v.name==arg.name
        false
      end
      if guarded && writes.empty?
        edges<<[span,"guard"]
      else
        value=if Prism::CallNode===arg
          arg
        else
          raise unless writes.one? && writes.first.location.end_offset<arg.location.start_offset
          writes.first.value
        end
        key=%i[generate_code normalize_code].include?(value.name) ? ["::Oauth::DeviceGrant","true"] : ["::Oauth::TokenGenerator","false"]
        contract=key+[value.name.to_s,"result","::String"]
        raise unless table.include?(contract)
        defn=key.first+(key.last=="true" ? "." : "#")+value.name.to_s
        v=value.location
        producer=[file,{"line"=>v.start_line,"column"=>v.start_column},{"line"=>v.end_line,"column"=>v.end_column},value.name.to_s]
        indexes.each do |index|
          hits=index.fetch(producer)
          raise unless hits.one? && hits.first.last.values_at("kind","method_decls","return_type")==["typed",[defn],"::String"]
        end
        edges<<[span,"result",contract,producer]
      end
    end
    n.compact_child_nodes.each{|v|visit.call(v,parents+[n])}
  end
  visit.call(tree.value,[])
end
raise unless edges.size==12 && ref.size==12
fixtures=IO.popen(["git","-C",root,"ls-files","--","test/fixtures/*.yml"], &:read).lines.map(&:chomp)
raise unless system("git","-C",root,"diff","--quiet","HEAD","--","test/fixtures")
fixtures.each do |file|
  File.readlines(File.join(root,file)).each_with_index do |line,i|
    next unless line.include?("TokenDigester.digest")
    tree=Prism.parse(line[/<%=(.*?)%>/,1])
    n=tree.value.breadth_first_search{|v|Prism::CallNode===v && v.name==:digest}
    raise unless tree.success? && Prism::InterpolatedStringNode===n.arguments.arguments.first
    edges<<[[file,i+1],"fixture"]
  end
end
p edges.map{|e|e[1]}.tally
raise unless edges.size==25
FileUtils.cp_r(base,out)
file=out+"/oauth/token_digester.rbs"
src=File.read(file)
unless hold.intersect?(%w[all closed guard fixture result])
  raise unless src.sub!("def digest: (untyped raw_token)","def digest: (::String raw_token)")
end
RBS::Parser.parse_signature(src)
File.write(file,src)
File.write(out+".json",JSON.pretty_generate({boot:boot,edges:edges,held:hold,
 requires:{closed:"pinned calls and fixtures only, unchanged lookup",guard:"ordinary String test, same local and no intervening writes",
 result:"selected generator or normalizer contract and dominating assignment",fixture:"standard interpolation normal return"},
 verified:false,rename:false}))
