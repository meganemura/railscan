require_relative "navigation_flow"

def infer(body,alternate:false)
  tree = Prism.parse("def show; #{body}; end")
  raise unless tree.success?
  fn = tree.value.statements.body.first
  nodes = [fn]
  nodes.each { nodes.concat(_1.compact_child_nodes) }
  pairs = nodes.grep(Prism::CallNode).to_h do |n|
    row = {"kind"=>"typed","method_decls"=>["::#{NavigationFlow::API}##{n.name}"]}
    [[n.location.start_offset,n.location.end_offset,n.name.to_s],[row,alternate ? row.merge("kind"=>"untyped") : row]]
  end
  NavigationFlow.infer(fn,pairs)&.first
end
raise unless infer("if found; link_to(path); end")=="::String?"
raise unless infer("if found; link_to(path); else; button_to(path); end")=="::String"
raise if infer("if found; link_to(path); else; unknown; end")
raise if infer("button_to(path) { break 2 }")
raise if infer("link_to(path)",alternate:true)
raise if infer("return 1 if test; link_to(path)")
raise if infer("other.link_to(path)")

# Same packing boundary as a Ruby method with three optional positionals.
def pack(name=nil,options=nil,html=nil,&block)
  html,options = options,name if block
  [options,html,block_given?]
end
def forward(url,**,&)
  pack(url,class: "btn",**,&)
end
raise unless forward("path",disabled:true)==[{class:"btn",disabled:true},nil,false]
raise unless forward("path",disabled:true) {}==["path",{class:"btn",disabled:true},true]
