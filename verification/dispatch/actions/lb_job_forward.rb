require "json"
require "rbs"
require "digest"
base,report,out=ARGV
raise if File.exist?(out)
raise "propagate only the full entry experiment" unless ENV["HOLD"].to_s.empty?
files=JSON.parse(File.read(report))["files"].select{|f|f["kind"]=="ruby"}
raise unless files.size==136 && files.all?{|f|f["status"]=="typed" && f["unchecked"]==[]}
calls=files.flat_map{|f|f["calls"].to_a.map{|c|[f["path"],c]}}
Dir.mkdir(out)
edits=[]
Dir.glob("*.rbs",base:base).each do |path|
  source=File.read(File.join(base,path))
  decl=RBS::Parser.parse_signature(source).last.first
  changes=[]
  decl.members.grep(RBS::AST::Members::MethodDefinition).each do |m|
    next unless m.name!=:perform && m.kind==:instance && m.overloads.one?
    args=m.overloads.first.method_type.type.required_positionals
    target=decl.name.to_s+"#"+m.name.to_s
    sites=calls.select{|_,c|c["method_name"]==m.name.to_s}
    next if sites.empty?
    next unless sites.all?{|p,c|p=="app/jobs/"+path.sub(/rbs$/,"rb") && c["kind"]=="typed" && c["method_decls"]==[target] && c["arguments"].size==args.size && c["arguments"].all?{|a|a["node"]=="lvar"} && c["keywords"]=={} && c["keyword_splats"]==[]}
    args.each_with_index do |arg,i|
      next unless arg.type.location.source=="untyped"
      types=sites.map{|_,c|c["arguments"][i]["type"]}.uniq
      next unless types.one? && types.first.match?(/\A::[A-Z]\w*\z/)
      changes<<[arg.type.location,types.first]
      edits<<{target:,i:,types:,sites:sites.map{|p,c|[p,c["start"]]}}
    end
  end
  changes.sort_by{|l,_|l.start_pos}.reverse_each{|l,t|source[l.start_pos...l.end_pos]=t}
  RBS::Parser.parse_signature(source)
  File.write(File.join(out,path),source)
end
p edits.map{|e|e.values_at(:target,:i,:types)}
File.write(out+".json",JSON.generate({edits:,report:Digest::SHA256.file(report).hexdigest,base:,deps:%w[complete_entry_set stable_dispatch current_job_premises],verified:false,rename:false}))
