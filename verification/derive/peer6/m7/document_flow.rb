require_relative "forward_catalog"
app,base,out=ARGV
pin("#{app}/test/test_helpers/client_metadata_document_test_helper.rb","b1775e6fb61033128b9cd4e431ae21e845416c8e8efd4f893735a120b77451e6")
pin("#{base}/certificate.json","724afbb10fa1893fa188d5f0125bba11f861784cb637759bc84a6cf319bbb292")
def supplied(kw,parents)
  kind="omitted"
  kw.each do |item|
    case item
    when Prism::AssocSplatNode
      raise unless item.slice=="**metadata"
      loop_node=parents.reverse.find{|x|Prism::CallNode===x && x.name==:each}
      raise unless loop_node.block.parameters.slice=="|metadata|" &&
        loop_node.block.body.body.first.name==:serve_metadata_document &&
        Prism::ArrayNode===loop_node.receiver && loop_node.receiver.elements.size==11
      loop_node.receiver.elements.each do |el|
        raise unless Prism::HashNode===el && el.elements.all?{|a|
          Prism::AssocNode===a && Prism::SymbolNode===a.key && !%w[code body].include?(a.key.value)}
      end
    when Prism::AssocNode
      raise unless Prism::SymbolNode===item.key
      next unless item.key.value=="body"
      value=item.value
      kind=case value
      when Prism::StringNode,Prism::InterpolatedStringNode then "literal"
      when Prism::CallNode
        raise unless value.name==:to_json && !value.arguments && !value.block &&
          [Prism::ArrayNode,Prism::HashNode].include?(value.receiver.class)
        "json"
      else "unknown"
      end
    else raise item.slice
    end
  end
  kind
end
def traverse(x,parents=[],&fn)
  yield x,parents
  x.compact_child_nodes.each{|n|traverse(n,parents+[x],&fn)}
end
sites=[]
uses=[]
files={}
Dir.glob("#{app}/{app,lib,test}/**/*.rb").sort.each do |f|
  t=Prism.parse_file(f)
  raise f unless t.success?
  path=f.delete_prefix(app+"/")
  files[path]=Digest::SHA256.file(f).hexdigest
  traverse(t.value) do |n,parents|
    next unless Prism::CallNode===n
    if n.name==:serve_metadata_document
      args=n.arguments.arguments
      raise unless !n.receiver && args.size==2 && Prism::KeywordHashNode===args.last
      sites<<[path,n.location.start_line,supplied(args.last.elements,parents)]
    elsif n.name==:documents
      uses<<[path,n.location.start_line,parents.last.name]
    end
  end
end
raise uses.inspect unless uses==[["test/test_helpers/client_metadata_document_test_helper.rb",29,:fetch],["test/test_helpers/client_metadata_document_test_helper.rb",51,:[]=]]
raise sites.size.to_s unless sites.size==34
Dir.mkdir(out)
File.write("#{out}/facts.json",JSON.generate({sources:files,sites:sites,uses:uses}))
File.write("#{out}/inputs.json",JSON.generate(sites.map(&:last)+["unknown"]))
%w[ScanYield DocumentFlow].each{|name|FileUtils.cp("#{__dir__}/#{name}.lean",out)}
Dir.chdir(out) do
  abort unless system("lean","-o","ScanYield.olean","ScanYield.lean")
  log,ok=Open3.capture2e({"LEAN_PATH"=>Dir.pwd},"lean","--run","DocumentFlow.lean","inputs.json")
  raise log unless ok.success? && !log.include?("sorryAx") && JSON.parse(log.lines.last)==[true]*34+[false]
end
p [files.size,sites.map(&:last).tally]
