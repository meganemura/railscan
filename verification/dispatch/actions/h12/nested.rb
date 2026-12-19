require "json"
require "prism"
require "digest"
manifest,out=ARGV
data=JSON.parse(File.read(manifest))
held=ENV.fetch("HOLD","").split(",")
sig=File.read("#{out}/sig/request.rbs")
raise unless sig.include?("type request_value = nil | bool | ::String | ::Integer | ::Float | ::ActionDispatch::Http::UploadedFile | ::ActionController::Parameters | ::Array[request_value]")
proof=[]
generated=ENV["GENERATED"]=="1" ? JSON.parse(File.read("#{out}/generated-proof.json"))["proof"].select{|r|r["active"]} : []
records=data["rows"].select{|r|r[4] && r.last=="[]"}.group_by(&:first).filter_map do |path,rows|
  source=File.read("#{out}/#{path}")
  raise unless Digest::SHA256.hexdigest(source)==data["pins"].fetch(path)
  tree=Prism.parse(source).value
  parents={}
  tree.breadth_first_search do |n|
    n.compact_child_nodes.each{|child|parents[child]=n}
    false
  end
  lines=rows.filter_map do |_,scope,pos,expr,*|
    node=tree.breadth_first_search{|n|Prism::CallNode===n && n.location.start_line==pos["line"] && n.location.start_column==pos["column"] && n.name==:[] && n.receiver&.slice==expr}
    raise unless node && node.slice.match?(/\Aparams\[:\w+\]\[:\w+\]\z/) && !node.block
    deps=%w[standard_parser no_external_params no_parameter_injection stable_dispatch ordinary_upload no_instrumentation standard_index no_missing_hook symbol_not_integer]+[path,expr,node.slice]
    parent=parents.fetch(node)
    direct=Prism::CallNode===parent && parent.receiver.equal?(node)
    consumer=direct ? parent.name : parent.type
    selected=generated.any?{|r|r["path"]==path && r["pos"]==pos} || ENV["ALL_NESTED"]=="1" || %i[to_s == if_node unless_node].include?(consumer)
    active=selected && (deps&held).empty?
    proof<<{path:,scope:,pos:,expr:node.slice,deps:,active:,consumer:,selected:,normal:"ActionController::Parameters",type_error:%w[Array Integer String],missing:%w[NilClass TrueClass FalseClass Float ActionDispatch::Http::UploadedFile]}
    [node.location.start_offset,node.slice,"::request_value"].join("\t") if active
  end
  [path,*lines].join("\n")+"\n\n"+source unless lines.empty?
end
File.write("#{out}/nested.tsv",records.join("\0"))
File.write("#{out}/nested-proof.json",JSON.pretty_generate({proof:,held:,pins:data["pins"],verified:false}))
