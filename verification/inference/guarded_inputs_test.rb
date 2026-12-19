require_relative "guarded_inputs"
def check(expr,extra="",type="::Session | nil")
  src = "module Auth; def run; #{expr}; end; private; def use(x); end; end"
  parsed = Prism.parse(src)
  raise unless parsed.success?
  mod = parsed.value.statements.body.first
  queue = [mod]
  pairs = []
  queue.each do |n|
    queue.concat(n.compact_child_nodes)
    next unless Prism::CallNode === n
    row = {"kind"=>"typed","method_decls"=>["::Auth##{n.name}"],"return_type"=>n.name == :lookup ? "(::Session | nil)" : "untyped"}
    pairs << [[n.location.start_offset,n.location.end_offset,n.name.to_s],row,row]
  end
  GuardedInputs.infer(mod,"Auth","use",pairs,{["Auth","instance","lookup"]=>{types:[type]}},[src,extra])&.fetch(:type)
end
guard = "if x = lookup; use x; end"
raise unless check(guard) == "::Session"
raise unless check("use(:a); use(:b)") == "::Symbol"
raise if check(guard,"send(:use, nil)")
raise if check(guard,"","::Money?")
raise if check("if x = lookup; x=nil; use x; end")
raise if check("if x = lookup; nil; else; use x; end")
raise if check("use(:ok); use(input)")
raise if check("use(:ok); use(nil)")
puts "guarded inputs OK"
