require_relative "forward_catalog"
require_relative "send_path"
app,facts,root,status,sites,out=ARGV
pin("tmp/r91/tx8/inventory.rb","8f31f6efe3896bd893dcea8ebdfb107ccd934c5828fe2dde3a1d60a9d14ecbbc")
require File.expand_path("tmp/r91/tx8/inventory")
fs=JSON.parse(pin(facts,"b54a88c7de84149beb1087a8c0f31ea1e5f32fbe6ec2c4aba025f780e4a23f0b"))
bundle=JSON.parse(pin(status,"cfafdf817ae011e6d77b28909bfbecb2d5533c216667bab651eb18f58f4a892f"))
targets=bundle.fetch("keys")
models=fs.fetch("models").map{|m|m.fetch("name")}
ns=fs.fetch("namespaces").to_h{|n|[n.fetch("name"),n]}
paths=models.to_h{|h|[h,walk(ns,h).uniq]}
read=JSON.parse(pin("#{root}/effective/effective.json","66003507dd0c1ec051fb532cdccafbd1848bd7b658e3cf94c06266a9b2bb7628")).last
types=read.to_h do |x|
  k=JSON.parse(JSON.parse(x.fetch("key")).first).drop(1)
  [k,x["branches"].map{|t|RBS::Parser.parse_method_type(t).type}]
end
rows=[]
forks=[]
Dir.chdir(app) do
  Dir.glob("app/**/*.rb").sort.each do |path|
    src=File.binread(path)
    ast=Prism.parse(src)
    raise path unless ast.success?
    Inventory.walk(ast.value) do |d,o,s|
      key=["::"+o,s.to_s,d.name.to_s]
      arms=types[key]
      next unless arms&.one? && d.body.is_a?(Prism::StatementsNode)
      next if d.breadth_first_search{|x|%i[return_node break_node retry_node redo_node rescue_node ensure_node].include?(x.type)}
      n=d.body.body.last
      ctx="direct"
      if Prism::IfNode===n && Prism::ElseNode===n.subsequent && !s
        tails=[n.statements,n.subsequent.statements].map{|part|part&.body&.last}
        if tails.all?{|t|Prism::CallNode===t && !t.receiver && !t.block}
          forks << [key,path,n,tails]
        end
      end
      if Prism::IfNode===n && !n.subsequent && n.statements
        ctx="guarded"
        n=n.statements.body.last
      elsif Prism::CallNode===n && !n.receiver && n.name==:transaction && Prism::BlockNode===n.block && n.block.body.is_a?(Prism::StatementsNode)
        ctx="transaction"
        n=n.block.body.body.last
      end
      next unless Prism::CallNode===n && !n.safe_navigation? && !n.block
      next unless targets.any?{|k|k.end_with?("#"+n.name.to_s)}
      if n.receiver.nil? && !s
        hosts=paths.select{|_,p|p.include?(o)}.keys
        binding="self"
      elsif Prism::LocalVariableReadNode===n.receiver
        bind=n.receiver.name
        i=d.parameters&.requireds&.index{|arg|arg.respond_to?(:name) && arg.name==bind}
        next unless i && n.receiver.depth.zero?
        next if d.body.breadth_first_search{|x|x.type.to_s.start_with?("local_variable_") && x.type!=:local_variable_read_node && x.name==bind}
        arg=arms.first.required_positionals[i]
        next unless arg && arg.name==bind && RBS::Types::ClassInstance===arg.type
        hosts=[arg.type.to_s.delete_prefix("::")]
        binding=bind.to_s
      else
        next
      end
      next unless hosts.one? && paths.key?(hosts.first)
      host=hosts.first
      target="::#{host}##{n.name}"
      next unless targets.include?(target)
      blocked=[n.name.to_s]
      if n.name==:update!
        blocked.concat(%w[save! create_or_update with_transaction_returning_status implicit_persistence_transaction])
      end
      raise target if paths.fetch(host).any?{|k|ns.fetch(k)["defined_methods"].any?{|m|!m["singleton"] && blocked.include?(m["name"])}}
      rows << {key:,site:[path,Digest::SHA256.hexdigest(src),n.location.start_offset,n.location.end_offset,target,ctx],
        binding:,host:,chain:paths.fetch(host),result:arms.first.return_type.to_s}
    end
  end
end
expected=JSON.load_file(sites).values
p [rows.size,expected.size,rows.map{|r|r[:binding]}.tally]
raise (expected-rows.map{|r|r[:site]}).inspect unless rows.map{|r|r[:site]}.sort==expected.sort
def normalize_result(s)
  ["true | nil","nil | true"].include?(s) ? "true?" : s
end
graph=rows.map do |r|
  i=expected.index(r[:site])
  u=bundle["uses"].fetch(i)
  result=normalize_result(r[:result])
  raise unless u.fetch_values("target","ctx","result")==r[:site].last(2)+[result]
  {key:r[:key].join("#"),result:,direct:i,edges:[],anchor:r}
end
forks.each do |key,path,node,tails|
  edges=tails.map{|t|[key.first,"false",t.name.to_s].join("#")}
  children=edges.map{|k|graph.find{|r|r[:key]==k}}
  next if children.include?(nil)
  raise unless children.map{|c|c[:anchor][:host]}.uniq.one?
  graph << {key:key.join("#"),result:normalize_result(types.fetch(key).first.return_type.to_s),
    direct:nil,edges:,anchor:{path:,start:node.location.start_offset,stop:node.location.end_offset,
    digest:Digest::SHA256.hexdigest(node.slice),host:children.first[:anchor][:host]}}
end
p graph.drop(rows.size)
File.write(out,JSON.generate(graph))
