require "prism"
require "json"
require "digest"
app,ledger,out=ARGV
raise unless Digest::SHA256.file(ledger).hexdigest=="c53ee69f2d1f13c5de79eb682b9c743fe63c318e32e9c031fc208ed5244de4c0"
j=JSON.load_file(ledger)
index={}
j["rows"].each_with_index do |r,i|
  next unless r["direct"].one?
  pos=r["direct"].first
  raise if index.key?(pos)
  index[pos]=i
end
cases=[]
j["files"].each do |file,sha|
  src=File.read("#{app}/#{file}")
  raise unless Digest::SHA256.hexdigest(src)==sha
  ast=Prism.parse(src)
  raise unless ast.success?
  ns=[ast.value]
  ns.each{|n|ns.concat(n.compact_child_nodes)}
  ns.grep(Prism::DefNode).each do |node|
    i=index[[file,node.location.start_line]]
    next unless i
    body=[node]
    body.each{|n|body.concat(n.compact_child_nodes)}
    refs=body.grep(Prism::LocalVariableWriteNode)
    refs.each do |ref|
      next unless Prism::ArrayNode===ref.value || Prism::HashNode===ref.value
      names=[ref.name]
      loop do
        size=names.size
        refs.each{|r|names<<r.name if Prism::LocalVariableReadNode===r.value && names.include?(r.value.name) && !names.include?(r.name)}
        break if names.size==size
      end
      calls=body.grep(Prism::CallNode).select{|c|Prism::LocalVariableReadNode===c.receiver && names.include?(c.receiver.name) && %i[<< push append unshift prepend concat []= replace insert merge! update store].include?(c.name)}
      next if calls.empty?
      cases<<[i,file,node.name,ref.name,ref.value.type,ref.value.slice,calls.map{|c|[c.location.start_line,c.slice]}]
    end
  end
end
p [index.size,cases.size]
File.write(out,JSON.generate(cases))
