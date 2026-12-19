require "json"
require "prism"
require_relative "inputs238"
require_relative "params42"

def exact239(file,n,owner)
  loc=n.location
  rows=file.fetch("calls").select do |c|
    c["method_name"]==n.name.to_s &&
      c["start"].values_at("line","column")==[loc.start_line,loc.start_column] &&
      c["end"].values_at("line","column")==[loc.end_line,loc.end_column]
  end
  return unless rows.one?
  row=rows.first
  if owner
    return unless row["kind"]=="typed" && row["method_decls"]==[owner]
  else
    return unless row["kind"]=="untyped" && Array(row["method_decls"]).empty?
  end
  row.slice("kind","start","end","method_decls","method_name","receiver_type")
end

root=ARGV.fetch(0)
sources,files,holds,inputs=Inputs238.read(root,"verify230")
held=ENV.fetch("HOLD","").split(",")
rows=holds.filter_map do |(path,line,owner,name,single),*|
  next if single || !path.start_with?("app/controllers/")
  found=files.select{|f| f["path"]==path}
  next unless found.one?
  f=found.first
  tree=Prism.parse(sources.fetch(path))
  next unless tree.success?
  defs=tree.value.statements.body.grep(Prism::ClassNode).select{|c| "::#{c.constant_path.slice}"==owner}.flat_map{|c|c.body.body.grep(Prism::DefNode)}.select{|d|!d.receiver && d.name.to_s==name}
  next unless defs.one? && defs.first.location.start_line==line
  method=defs.first
  next if method.parameters || !method.body.is_a?(Prism::StatementsNode)
  body=method.body.body
  via=body.size>1
  permit=body.first
  if via
    next unless permit.is_a?(Prism::LocalVariableWriteNode) && body.last.is_a?(Prism::LocalVariableReadNode) &&
      permit.name==body.last.name
    # Accept only indexed mutation or a safe string operation on the local's members.
    next unless body[1...-1].all?{|n|n.is_a?(Prism::CallNode) &&
      (n.name==:[]= || n.name==:strip!) && n.slice.start_with?("#{permit.name}[")}
    permit=permit.value
  end
  next unless send_form?(permit,:permit)
  req=permit.receiver
  next unless send_form?(req,:require) && req.arguments.arguments.one? &&
    req.arguments.arguments.first.is_a?(Prism::SymbolNode)
  params=req.receiver
  next unless params.is_a?(Prism::CallNode) && params.slice=="params"
  unsafe=method.body.breadth_first_search do |n|
    !n.equal?(body.first) && (n.type.to_s.match?(/write|target|return|rescue|ensure|lambda|block_node|yield|break/) ||
      (n.is_a?(Prism::CallNode) && %i[binding eval local_variable_set].include?(n.name)))
  end
  next if unsafe
  sites=[exact239(f,params,"::ActionController::StrongParameters#params"),
    exact239(f,req,"::ActionController::Parameters#require"),exact239(f,permit,nil)]
  next unless sites.all?
  needs=%w[standard_request stable_require closed_value_domain parameters_permit no_other_permit no_missing_dispatch stable_lookup ordinary_control]
  needs<<req.arguments.arguments.first.slice
  needs<<"no_local_rebind" if via
  missing=needs & held
  {path:,line:,owner:,name:,sites:,via:,needs:,missing:,normal:missing.empty? ? "::ActionController::Parameters" : nil,
   rejected:"non-Parameters without permit: exceptional exit",verified:false}
end
p [rows.size,rows.count{|r|r[:normal]},rows.map{|r|r[:owner]}]
File.write("#{root}/exit239.json",JSON.pretty_generate({inputs:,rows:}))
