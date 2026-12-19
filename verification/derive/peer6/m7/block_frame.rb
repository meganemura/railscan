require_relative "forward_catalog"
require "ripper"
app,base,rails,ext,out=ARGV
pin("#{ext}/activesupport/lib/active_support/core_ext/module/attribute_accessors.rb","13a17a538f63cfcdad70377fa448a7a86ef5e97b81e325ca1644c6be69710894")
expected,decoded=JSON.parse(pin("#{base}/certificate.json","28b355cf927482fe1577ee3e3e23976376fa209a9ea49da3b483d322eacf2338"))
raise unless expected==decoded && expected.size==613
def collect(node,owner=[],single=false,&fn)
  case node
  when Prism::ClassNode,Prism::ModuleNode
    s=node.constant_path.slice
    owner=(s.start_with?("::") ? [] : owner)+s.delete_prefix("::").split("::")
    single=false
    node.body&.body&.grep(Prism::CallNode)&.each do |m|
      if !m.receiver && %i[mattr_accessor cattr_accessor].include?(m.name)
        a,opt,*rest=m.arguments.arguments
        next unless Prism::SymbolNode===a && rest.empty? && (!opt || opt.slice.start_with?("default:") && opt.elements.one?)
        [a.value,a.value+"="].product(%w[true false]).each do |name,kind|
          yield ["::"+owner.join("::"),kind,name],m
        end
        next
      end
      next unless !m.receiver && %i[attr_reader attr_accessor attr_writer].include?(m.name) && !m.block
      m.arguments.arguments.each do |a|
        next unless Prism::SymbolNode===a
        names=[]
        names<<a.value unless m.name==:attr_writer
        names<<a.value+"=" unless m.name==:attr_reader
        names.each{|name|yield ["::"+owner.join("::"),"false",name],m}
      end
    end
  when Prism::ConstantWriteNode
    if node.value.slice.start_with?("Struct.new(") && Prism::BlockNode===node.value.block
      collect(node.value.block,owner+[node.name.to_s],false,&fn)
      return
    end
  when Prism::SingletonClassNode
    return unless Prism::SelfNode===node.expression
    single=true
  when Prism::DefNode
    return if node.receiver && !Prism::SelfNode.eql?(node.receiver.class)
    yield ["::"+owner.join("::"),(single||!!node.receiver).to_s,node.name.to_s],node
    return
  when Prism::CallNode
    if node.block && node.name==:class_methods && !node.receiver
      collect(node.block,owner+["ClassMethods"],false,&fn)
      return
    end
  end
  node.compact_child_nodes.each{|c|collect(c,owner,single,&fn)}
end
risk=%i[block_given? iterator? binding eval class_eval instance_eval module_eval callcc]
index=Hash.new{|h,k|h[k]=[]}
files={}
extras=DATA.readlines.map do |line|
  hash,path=line.split
  pin("#{rails}/#{path}",hash)
  "#{rails}/#{path}"
end
(Dir.glob("#{app}/{app,lib,test}/**/*.rb").sort+extras).each do |path|
  src=File.binread(path)
  file=path.delete_prefix(app+"/").delete_prefix(rails+"/")
  files[file]=Digest::SHA256.hexdigest(src)
  tree=Prism.parse(src)
  raise path unless tree.success?
  collect(tree.value) do |key,n|
    nodes=[n]
    nodes.each{|x|nodes.concat(x.compact_child_nodes)}
    ops=nodes.map do |x|
      case x.type
      when :yield_node,:super_node,:forwarding_super_node,:forwarding_parameter_node,
          :forwarding_arguments_node,:block_parameter_node,:def_node
        x==n ? "ordinary" : x.type.to_s
      else
        if Prism::CallNode===x && risk.include?(x.name)
          x.name.to_s
        else
          "ordinary"
        end
      end
    end
    lexical=Ripper.lex(n.slice).filter_map do |_,type,text,_|
      text if (type==:on_kw && %w[yield super].include?(text)) ||
        (type==:on_ident && risk.include?(text.to_sym)) || (type==:on_op && text=="...")
    end
    # An exclusive range is not an argument forwarding expression.
    if lexical==["..."] && nodes.grep(Prism::RangeNode).one? && nodes.grep(Prism::RangeNode).first.operator_loc.slice=="..."
      lexical=[]
    end
    index[key]<<{kind:n.type,file:file,span:[n.location.start_offset,n.location.end_offset],sha:files[file],
      sites:ops+lexical,prism:ops.uniq-["ordinary"],lexical:lexical}
  end
end
rows=expected.filter_map do |e|
  next unless e["branches"].any?{|s|s.include?("?{ (?) -> untyped }")}
  key=JSON.parse(e.fetch("key")).drop(1)
  hits=index[key]
  if hits.one?
    hits.first.merge(key:key)
  else
    {key:key,sites:[hits.empty? ? "missing" : "ambiguous"]}
  end
end
raise unless rows.size==597
Dir.mkdir(out)
sites=rows.map{|r|r[:sites]}
path="#{out}/sites.json"
File.write(path,JSON.generate(sites+sites.map{|xs|xs+["super"]}))
log,ok=Open3.capture2e("lean","--run","#{__dir__}/BlockFrame.lean",path)
raise log unless ok.success? && !log.include?("sorryAx")
result=JSON.parse(log.lines.last)
raise unless result.size==1194 && result.drop(597).none?
rows.each_with_index do |row,i|
  row[:closed]=result[i]
  row[:flags]=row.delete(:sites).uniq-["ordinary"]
  raise unless row[:closed]==row[:flags].empty?
end
File.write("#{out}/audit.json",JSON.generate({files:files,rows:rows}))
p rows.map{|x|x[:flags]}.tally
p rows.select{|x|x[:flags]==["missing"]}.map{|r|r[:key].first}.tally
__END__
19313aa760cd4b485c51529ac81d15d92e941d956b0e4e6d59583d1cdd2a124d  actiontext/lib/action_text.rb
e9daed906c47975248cb5cd708379ea90dd65f4ee06637150cb9d94381fb5938  actiontext/lib/action_text/version.rb
fd24e94e5510d5688e9affa58397ca8e2f927b01f89aa15586b13a7530dfb4f6  actiontext/lib/action_text/gem_version.rb
1345020d2dea9f694d1102d1a637a91cd705acb740f3a7433c7a9fe4c7987b93  actiontext/lib/action_text/deprecator.rb
