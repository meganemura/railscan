require "json"
require "digest"
require "prism"
out,manifest,report=ARGV
calls=JSON.parse(File.read(report))["files"].to_h{|f|[f["path"],f["calls"]]}
held=ENV.fetch("HOLD","").split(",")
deps=%w[standard_parser no_external_params no_parameter_injection stable_dispatch ordinary_upload no_instrumentation]
data=JSON.parse(File.read(manifest))
proof=[]
records=data["rows"].select{|r|r[4] && r.last=="arguments_node"}.group_by(&:first).filter_map do |path,rows|
  src=File.read("#{out}/#{path}")
  raise unless Digest::SHA256.hexdigest(src)==data["pins"].fetch(path)
  lines=[]
  Prism.parse(src).value.breadth_first_search do |n|
    if Prism::CallNode===n && n.name.to_s.match?(/\A\w+=\z/) && n.arguments&.arguments&.size==1
      arg=n.arguments.arguments.first
      pos={"line"=>arg.location.start_line,"column"=>arg.location.start_column}
      if rows.any?{|r|r[2]==pos && r[3]==arg.slice}
        start={"line"=>n.location.start_line,"column"=>n.location.start_column}
        matches=calls.fetch(path).select{|c|c["start"]==start && c["method_name"]==n.name.to_s}
        next false unless matches.one? && matches.first["kind"]=="typed"
        declarations=matches.first["method_decls"]
        next false unless declarations&.one?
        owner,method=declarations.first.delete_prefix("::").split("#")
        model=owner.gsub(/([a-z])([A-Z])/,'\1_\2').downcase
        file="app/models/#{model}.rb"
        next false unless data["pins"][file]
        raise unless Digest::SHA256.file("#{out}/#{file}").hexdigest==data["pins"][file]
        next false unless Prism.parse_file("#{out}/#{file}").value.breadth_first_search{|m|Prism::DefNode===m && !m.receiver && m.name.to_s==method}
        next false unless (held & (deps+[file])).empty?
        proof<<[path,pos,n.name,arg.slice,declarations]
        lines<<[arg.location.start_offset,"params","+::ActionController::Parameters","::_RequestFields"].join("\t")
      end
    end
    false
  end
  [path,*lines].join("\n")+"\n\n"+src unless lines.empty?
end
File.write("#{out}/assignments.tsv",records.join("\0"))
File.write("#{out}/assignment-proof.json",JSON.pretty_generate({proof:,held:,deps:,report_hash:Digest::SHA256.file(report).hexdigest,pins:data["pins"],verified:false}))
p proof.map{|r|r[2]}
