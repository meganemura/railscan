require_relative "mint_replay"
require "prism"
require "ripper"
require "open3"
require "tmpdir"
root,out=ARGV
data=pin("#{root}/selected.tsv","e370ffedd7cde0ff473a42808e4f61e688cf5afd38f830a025cd186dddf2c0ff")
pins={
"lib/rack/events.rb"=>"7e49a77efad026e0835545dc75f666be35e58b5678b38c431fd2c6142d244e2c",
"lib/rack/files.rb"=>"284c37afa3f053d4f942f27da8cfe32437fa92f60832fbf3aa63390c072feaff",
"lib/rack/mock_request.rb"=>"e73b294593d0e71a0c1b2eebf464ccf30a73b39a312c02b28c6596aec4551cbb",
"lib/rack/multipart/parser.rb"=>"db79a42e9eb2f8bc18b2578ea5c1562f6aaff6fd31caec333c9add5f3326a696",
"lib/rack/null_logger.rb"=>"87ddd6ff62799fcf7a80f6ca06c406977ed8fe67a71abf9b82547d6ca2790cab",
}
def definitions(node,owner="", &block)
  case node
  when Prism::ClassNode,Prism::ModuleNode
    owner+="::"+node.constant_path.slice
  when Prism::DefNode
    yield owner+"#"+node.name.to_s,node unless node.receiver
    return
  end
  node.compact_child_nodes.each{|child|definitions(child,owner,&block)}
end
index={}
pins.each do |path,sha|
  tree=Prism.parse(pin("#{root}/rack-3.2.9/#{path}",sha))
  raise unless tree.success?
  definitions(tree.value) do |site,node|
    loc="#{path}:#{node.location.start_line}"
    raise if index.key?([loc,site])
    index[[loc,site]]=node
  end
end
rows=data.lines.filter_map do |line|
  site,result,loc,kind=line.chomp.split("\t")
  next unless kind=="empty"
  node=index.fetch([loc,site])
  body=Ripper.sexp(node.slice).dig(1,0,3)
  ty=RBS::Parser.parse_method_type("() -> #{result}").type.return_type
  raise unless ty.is_a?(RBS::Types::Bases::Nil)
  {site:site,source:loc,prism:node.body.nil?,ripper:body==[:bodystmt,[[:void_stmt]],nil,nil,nil],result:ty.to_s}
end
raise unless rows.size==39
File.write(out,JSON.pretty_generate(rows),mode:"wx")
Dir.mktmpdir do |tmp|
  {"SourceExits"=>"d1bc6ae07a241b81be83e330f82800895674fbf67326550fc8151a4cdff341ac",
   "Body"=>"ec78dc55bf6d0bf16b24b5937f48d0f7409347f75eea5cb8668aa32bbf05faef"}.each do |name,sha|
    File.write("#{tmp}/#{name}.lean",pin("#{root}/#{name}.lean",sha))
    log,ok=Open3.capture2e({"LEAN_PATH"=>tmp},"lean","-o","#{name}.olean","#{name}.lean",chdir:tmp)
    raise log unless ok.success? && !log.include?("sorryAx")
  end
  log,ok=Open3.capture2e({"LEAN_PATH"=>tmp},"lean","--run","#{__dir__}/EmptyReturn.lean",out)
  puts log
  raise log unless ok.success? && !log.include?("sorryAx") && JSON.parse(log.lines.last)==[39,[true,false,false,false]]
end
