require_relative "branch_input"

def run(guard="ok",left="a(x)",right="r=b(x)",missing=false)
  tree = Prism.parse("x = Feed.read(file); if #{guard}; #{left}; else; #{right}; end")
  raise unless tree.success?
  w,b = tree.value.statements.body
  queue = [w,b]
  index = {}
  queue.each do |n|
    queue.concat(n.compact_child_nodes)
    next unless Prism::CallNode === n
    hit = {"kind"=>"typed","method_decls"=>[n.name==:read ? "::Feed.read" : "::C.#{n.name}"]}
    k = [n.location.start_offset,n.location.end_offset,n.name.to_s]
    index[k] = [[k,hit,hit]] unless missing && n.name==:read
  end
  BranchInput.transfer(w,b,index,"C",{"::Feed.read"=>"::Value"})
end
raise unless run.map { _1[:name] }==%w[a b]
raise unless run("x=nil").empty?
raise unless run("ok","x=nil; a(x)").map { _1[:name] }==["b"]
raise unless run("ok","a(*x)","b(y)").empty?
raise unless run("ok","a(x)","b(x)",true).empty?
puts "branch input tests OK"
raise unless BranchInput.contract(["parse_file(path)"],closed:true).include?("-> ::String")
raise if BranchInput.contract(["Parsed.new(content:nil)"],closed:true).include?("-> ::String")
raise if BranchInput.contract([],closed:false).include?("-> ::String")
