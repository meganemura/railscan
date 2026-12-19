require "json"
require "prism"
require "action_controller"
require_relative "inputs238"
root=ARGV.fetch(0)
sources,files,holds,inputs=Inputs238.read(root,"verify230")
held=ENV.fetch("HOLD","").split(",")
class Foreign244
  def to_i = 1.25
end
domain=[nil,0,1,-1,2**32+1,1.75,"2","bad",[],{},false,true]
rows=holds.filter_map do |(path,line,owner,name,single),*|
  next if single || !path.start_with?("app/controllers/")
  method=Prism.parse(sources.fetch(path)).value.breadth_first_search do |n|
    n.is_a?(Prism::DefNode) && n.location.start_line==line && n.name.to_s==name && !n.receiver
  end
  next unless method && !method.parameters && method.body.is_a?(Prism::StatementsNode)
  first,guard,last=method.body.body
  next unless method.body.body.size==3 && first.is_a?(Prism::LocalVariableWriteNode) && last.is_a?(Prism::LocalVariableReadNode) && last.name==first.name
  next unless first.value.slice.match?(/\Aparams\[:\w+\]\.to_i\z/)
  key=first.value.receiver.arguments.arguments.first.unescaped.to_sym
  next unless guard.is_a?(Prism::IfNode) && guard.statements.body.one?
  write=guard.statements.body.first
  next unless write.is_a?(Prism::LocalVariableWriteNode) && write.name==first.name && write.value.is_a?(Prism::IntegerNode)
  next if guard.breadth_first_search{|n| !n.equal?(write) && n.type.to_s.match?(/write|target|return|rescue|ensure|lambda|block_node|yield|break/)}
  f=files.find{|file|file["path"]==path}
  evidence=[first.value.receiver.receiver,first.value.receiver,first.value].map do |n|
    loc=n.location
    entries=f["calls"].select{|c| c["method_name"]==n.name.to_s && c["start"].values_at("line","column")==[loc.start_line,loc.start_column] && c["end"].values_at("line","column")==[loc.end_line,loc.end_column]}
    raise unless entries.one?
    entries.first.slice("method_name","method_decls","kind","start","end")
  end
  next unless evidence.map{|e|e["method_decls"]}==[["::ActionController::StrongParameters#params"],["::ActionController::Parameters#[]"],nil]
  needs=%w[closed_scalar_tree standard_to_i ordinary_control stable_lookup no_binding_escape]
  host=Class.new {attr_accessor :params}
  host.class_eval(method.slice,path,line)
  receiver=host.new
  outcomes=(domain+[Foreign244.new]).map do |value|
    receiver.params=ActionController::Parameters.new(key=>value)
    begin
      result=receiver.public_send(name)
      raise "unexpected type" unless result.is_a?(Foreign244===value ? Float : Integer)
      result.class.to_s
    rescue NoMethodError=>e
      raise unless e.name==:to_i
      "missing"
    rescue ActionController::RoutingError
      "range"
    end
  end
  raise unless outcomes.last=="Float"
  {path:,owner:,name:,line:,key:,evidence:,needs:,outcomes:,active:!held.intersect?(needs),conditional:"::Integer"}
end
p rows.map{|r|[r[:owner],r[:active],r[:outcomes].tally]}
File.write("#{root}/page244.json",JSON.pretty_generate({inputs:,rows:}))
