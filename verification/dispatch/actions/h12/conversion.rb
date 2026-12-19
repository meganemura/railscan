require "json"
require "prism"
require "digest"
manifest,out=ARGV
data=JSON.parse(File.read(manifest))
held=ENV.fetch("HOLD","").split(",")
proof=[]
records=data["rows"].select{|r|r[4] && r.last=="to_i"}.group_by(&:first).filter_map do |path,rows|
  source=File.read("#{out}/#{path}")
  raise unless Digest::SHA256.hexdigest(source)==data["pins"].fetch(path)
  tree=Prism.parse(source).value
  lines=rows.filter_map do |_,scope,pos,expr,*|
    node=tree.breadth_first_search{|n|Prism::CallNode===n && n.location.start_line==pos["line"] && n.location.start_column==pos["column"] && n.slice==expr+".to_i"}
    raise unless node && node.name==:to_i && node.receiver.slice==expr && !node.arguments && !node.block
    deps=%w[standard_parser no_external_params no_parameter_injection ordinary_upload stable_dispatch no_instrumentation standard_to_i no_missing_hook]+[path,expr]
    active=(deps&held).empty?
    proof<<{path:,scope:,pos:,expr:,deps:,active:,normal:%w[NilClass String Integer Float],missing:%w[TrueClass FalseClass Array ActionController::Parameters ActionDispatch::Http::UploadedFile],exceptional:%w[FloatDomainError NoMethodError]}
    [node.location.start_offset,node.slice,"::Integer"].join("\t") if active
  end
  [path,*lines].join("\n")+"\n\n"+source unless lines.empty?
end
File.write("#{out}/conversion.tsv",records.join("\0"))
File.write("#{out}/conversion-proof.json",JSON.pretty_generate({proof:,held:,pins:data["pins"],verified:false}))
