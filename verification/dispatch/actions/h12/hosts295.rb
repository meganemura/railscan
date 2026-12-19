require_relative "memo293"
module Hosts295
  module_function
  def walk(n,scope,host,path,index,slots,defs)
    case n
    when Prism::ClassNode,Prism::ModuleNode
      m=Memo293.resolve(n.constant_path.slice,scope) unless scope.empty?
      scope=Module===m ? [m]+scope.reject{|k|k==Object} : []
      host=nil
    when Prism::SingletonClassNode
      scope=[]
      host=nil
    when Prism::DefNode
      host=n.receiver ? nil : scope.first
      defs[[path,n.location.start_line]]=[n,scope] if host
    end
    if n.type.to_s.match?(/instance_variable_.*(write|target)_node/) && slots.include?(n.name)
      index[n.name]<<[host,path,n]
    elsif Prism::CallNode===n && %i[attr_accessor attr_writer attr].include?(n.name)
      n.arguments&.arguments&.each do |a|
        next unless Prism::SymbolNode===a || Prism::StringNode===a
        slot="@#{a.unescaped}".to_sym
        index[slot]<<[n.receiver ? nil : scope.first,path,n] if slots.include?(slot)
      end
    end
    n.compact_child_nodes.each{|c|walk(c,scope,host,path,index,slots,defs)}
  end
end
input=JSON.parse(File.read(ARGV.first))
defs={}
index=Hash.new{|h,k|h[k]=[]}
slots=input.filter_map{|r|r["result"]["slot"]&.to_sym if Hash===r["result"]}
input.select{|r|r["result"]=="writers"}.each do |r|
  n=Prism.parse_file(r["path"]).value.breadth_first_search{|x|Prism::DefNode===x && x.location.start_line==r["line"]}
  slots<<n.body.body.first.name
end
pins={}
%w[csv parser rbs].each do |gem|
  Dir["#{Gem.loaded_specs.fetch(gem).full_gem_path}/lib/**/*.rb"].sort.each do |file|
    src=File.read(file)
    pins[file]=Digest::SHA256.hexdigest(src)
    next unless slots.any?{|s|src.include?(s.to_s.delete_prefix("@"))}
    tree=Prism.parse(src)
    raise file unless tree.success?
    Hosts295.walk(tree.value,[Object],nil,file,index,slots,defs)
  end
end
certs={}
input.each do |r|
  next unless Hash===r["result"] || r["result"]=="writers"
  d,scope=defs.fetch([r["path"],r["line"]])
  n=d.body.body.first
  fact=Memo293.infer(d,scope,r["path"],{n.name=>[n]})
  raise unless Hash===fact
  certs[n]=fact
end
hosts=ObjectSpace.each_object(Class).select(&:name)
rows=certs.flat_map do |n,fact|
  owner=Object.const_get(fact[:owner])
  hosts.select{|h|h<=owner}.sort_by(&:name).map do |h|
    chain=h.ancestors
    selected=h.instance_method(fact[:name]).owner
    writes=index.fetch(n.name).map do |m,file,w|
      status=if !m then :unknown
      elsif !chain.include?(m) then :disjoint
      elsif certs.dig(w,:target)==fact[:target] then :matching
      elsif Prism::InstanceVariableWriteNode===w && [Prism::NilNode,Prism::FalseNode].include?(w.value.class) then :reset
      else :conflict end
      [m&.name,file,w.location.start_line,status]
    end
    reason=if selected!=owner then :shadowed
    elsif writes.any?{|w|%i[unknown conflict].include?(w.last)} then :hold
    else :conditional end
    {host:h.name,chain:chain.map(&:name),selected:selected.name,fact:,writes:,reason:}
  end
end
File.write(ARGV.fetch(1),JSON.pretty_generate({pins:,rows:}))
p [pins.size,rows.map{|r|r[:reason]}.tally]
rows.reject{|r|r[:reason]==:conditional}.each{|r|p [r[:host],r[:reason],r[:writes].select{|w|%i[unknown conflict].include?(w.last)}]}
