require "prism"
require "digest"
require "json"
require "rbs"
root=ARGV.fetch(0)
paths=Dir["#{root}/app/**/*.rb"].sort
writes=Hash.new{|h,k|h[k]=[]}
memo=[]
owners={}
paths.each do |path|
  tree=Prism.parse_file(path)
  raise path unless tree.success?
  tree.value.breadth_first_search do |n|
    case n
    when Prism::ClassNode
      if Prism::ConstantReadNode===n.constant_path && n.superclass&.slice=="ApplicationRecord"
        n.body&.body&.each{|m|owners[m]=n if Prism::DefNode===m}
      end
    when Prism::CallNode
      if [:attr_writer,:attr_accessor,:attr].include?(n.name)
        n.arguments&.arguments&.each{|a|writes["@#{a.unescaped}"]<<[path,n.location.start_offset] if Prism::SymbolNode===a || Prism::StringNode===a}
      end
    when Prism::DefNode
      b=n.body
      if !n.receiver && !n.parameters && Prism::StatementsNode===b && b.body.one? && Prism::InstanceVariableOrWriteNode===b.body.first
        memo<<[path,n,b.body.first]
      end
    else
      if n.type.to_s.match?(/instance_variable_.*(write|target)_node/)
        writes[n.name.to_s]<<[path,n.location.start_offset]
      end
    end
    false
  end
end
rows=memo.map do |path,n,w|
  sites=writes[w.name.to_s]
  row={path:,method:n.name,slot:w.name,writes:sites,rhs:w.value.slice,line:w.location.start_line}
  next row.merge(hold:"other writer") unless sites==[[path,w.location.start_offset]]
  call=w.value
  mid=call.receiver if Prism::CallNode===call
  next row.merge(hold:"shape") unless Prism::CallNode===mid && Prism::CallNode===mid.receiver
  assoc=mid.receiver.name
  contract=case call.slice
  when /\A#{assoc}\.where\(\w+: nil\)\.count\z/ then "ungrouped ordinary synchronous count"
  when /\A#{assoc}\.to_a\.size\z/ then "collection to_a and Array size"
  end
  next row.merge(hold:"contract") unless contract
  file="#{root}/sig/sigfactory/#{File.basename(path,'.rb')}.rbs"
  lines=File.readlines(file)
  owner=owners.fetch(n)
  raise path unless lines.include?("class ::#{owner.constant_path.name} < ::ApplicationRecord\n")
  macros=owner.body.body.select{|m|Prism::CallNode===m && !m.receiver && m.name==:has_many && !m.block && m.arguments&.arguments&.first&.slice==":#{assoc}"}
  raise path unless macros.one?
  row.merge!(owner:owner.constant_path.name,association:macros.first.slice)
  fact=lines.grep(/^  def #{assoc}: \(\) -> ::\w+::ActiveRecord_Associations_CollectionProxy$/)
  target=lines.each_index.select{|i|lines[i].match?(/^  def #{n.name}: \(\) .* -> untyped$/)}
  raise path unless fact.one? && target.one?
  next row.merge(hold:"withdrawn") if ENV["HOLD"]==assoc.to_s
  lines[target.first]=lines[target.first].sub(/ -> untyped$/," -> ::Integer")
  RBS::Parser.parse_signature(lines.join)
  File.write(file+".new",lines.join)
  File.rename(file+".new",file)
  row.merge(contract:,fact:fact.first.strip,type:"::Integer",verified:false)
end
p rows.map{|r|r.values_at(:method,:hold,:type)}
File.write("#{root}/memo.json",JSON.pretty_generate({rows:,requires:%w[closed_writers initially_nil stable_associations stable_core no_external_state no_hidden_DSL_writes],sources:paths.to_h{|p|[p,Digest::SHA256.file(p).hexdigest]}}))
