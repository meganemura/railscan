require_relative 'wb_public_path'
api=ENV['PUBLIC_PATH']=='1'
require_relative 'wb_map_path'
map_mode=ENV['MAP_PATH']=='1'
require_relative 'wb_hash_path'
hash_mode=ENV['HASH_PATH']=='1'
require_relative 'wb_chain_path'
chain=ENV['CHAIN_PATH']=='1'
holds=[]
require_relative 'wb_reader_path'
reader=ENV['READER_PATH']=='1'
require_relative 'wb_join_path'
join=ENV['JOIN_PATH']=='1'
require_relative 'wb_boolean_path'
boolean=ENV['BOOLEAN_PATH']=='1'
require "prism"
require "rbs"
require "digest"
require "fileutils"
require "json"
root,full,index,coverage,prior,out=ARGV
raise if File.exist?(out)
facts=JSON.parse(File.read(full+"/facts.json"))
ledger=JSON.parse(File.read(index))
raise unless ledger["boot"]==Digest::SHA256.file(full+"/facts.json").hexdigest
rows=JSON.parse(File.read(coverage))
raise unless rows.size==286 && rows.map { _1["key"] }.uniq.size==286
mods=facts["models"].to_h { [_1["name"],_1] }
plans=[]
work=[]
rows.select { _1["after"]=="unknown_return" }.each do |r|
  owner,kind,name=r["key"]
  path=r["file"]
  src=File.read("#{root}/#{path}")
  sha=Digest::SHA256.hexdigest(src)
  raise unless sha==facts["inputs"]["files"].fetch(path)
  nodes=[Prism.parse(src).value]
  nodes.each { nodes.concat(_1.compact_child_nodes) }
  fn=nodes.find { Prism::DefNode===_1 && _1.location.start_line==r["line"] && _1.name.to_s==name }
  if hash_mode
    edge=fn && HashPath.inspect_exit(fn,nodes)
    next unless edge
    if edge[:reason]
      holds << edge.merge(key:r["key"],path:path,line:r["line"])
    else
      plans << {key:r["key"],path:path,line:r["line"],type:edge[:type],exit:edge[:source],
        edges:[edge],ids:[sha,ledger["boot"],owner+":lookup",*edge[:ids]]}
    end
    next
  end
  if chain && fn
    file=prior+"/"+path.delete_prefix("app/models/").sub(/\.rb$/,".rbs")
    edge=ChainPath.inspect_exit(fn,owner,mods,file)
    next unless edge
    if edge[:reason]
      holds << edge.merge(key:r["key"])
    elsif kind=="instance"
      plans << {key:r["key"],path:path,line:r["line"],type:edge[:type],exit:edge[:source],
        edges:[edge],ids:[sha,ledger["boot"],owner+":lookup",*edge[:ids]]}
    end
    next
  end
  next unless fn && Prism::StatementsNode===fn.body && fn.body.body.size==1
  call=fn.body.body.first
  if api
    body=[call]
    body.each { body.concat(_1.compact_child_nodes) }
    next if body.any? { _1.type.to_s.match?(/return|break|next_node|yield|rescue/) }
    type,ids=PublicPath.prove(call,owner,kind,ledger,mods,prior,path)
    next unless type
    plans << {key:r["key"],path:path,line:r["line"],type:type,exit:call.slice,
      ids:[sha,ledger["boot"],Digest::SHA256.file(index).hexdigest,owner+":lookup",*ids]}
    next
  end
  if map_mode
    next unless kind=="instance"
    next if nodes.any? { _1.type.to_s.match?(/break|return|next_node/) && _1.location.start_line.between?(fn.location.start_line,fn.location.end_line) }
    edge=MapPath.prove(call,nodes)
    next unless edge
    plans << {key:r["key"],path:path,line:r["line"],type:"::Array[::String]",exit:call.slice,
      edges:[edge],ids:[sha,ledger["boot"],owner+":lookup",*edge[:ids]]}
    next
  end
  if reader
    next unless kind=="instance"
    body=[call]
    body.each { body.concat(_1.compact_child_nodes) }
    next if body.any? { _1.type.to_s.match?(/return|break|yield|block_node/) }
    hosts=ledger["orders"].select { !_1["single"] && _1["chain"].include?(owner) }.map { _1["host"] }
    next if hosts.empty?
    edges=hosts.map { |h| [h,ReaderPath.prove(call,h,mods)] }
    next unless edges.all?(&:last) && edges.map { _1.last.first }.uniq.one?
    ids=edges.flat_map { |h,e| [h+":lookup",*e[1]] }
    plans << {key:r["key"],path:path,line:r["line"],type:edges.first.last.first,exit:call.slice,
      edges:edges,ids:([sha,ledger["boot"],Digest::SHA256.file(index).hexdigest,*ids]).uniq}
    next
  end
  if join

    body=[call]
    body.each { body.concat(_1.compact_child_nodes) }
    next if body.any? { _1.type.to_s.match?(/return|break|retry|rescue|ensure|yield/) }
    exits=JoinPath.paths(call,kind=="instance" ? owner : nil,mods)
    next unless exits
    types=exits.map { _1[:type] }.uniq
    next unless (types-["nil"]).size==1
    ids=exits.flat_map { |e| [e[:id],e[:receiver] && e[:receiver]+":lookup"] }.compact
    plans << {key:r["key"],path:path,line:r["line"],type:(types-["nil"]).first+(types.include?("nil") ? "?" : ""),
      exit:call.slice,edges:exits,ids:([sha,ledger["boot"],owner+":lookup"]+ids).uniq}
    next
  end
  if boolean

    edges=[]
    if Prism::AndNode===call && BooleanPath.prove(call,{},edges)
      plans << {key:r["key"],path:path,line:r["line"],type:"bool",exit:call.slice,edges:edges,
        ids:[sha,owner+":lookup",*edges.map { _1[:contract].split("@").first }].uniq}
    end
    next
  end
  next unless Prism::CallNode===call

  work << [r,sha,call]
end
loop do
  before=plans.size
  work.each do |r,sha,call|
    owner,kind,name=r["key"]
    next if plans.any? { _1[:key]==r["key"] }
    ids=[sha,owner+":lookup"]
    node=call
    while Prism::CallNode===node && node.call_operator=="." && !node.block &&
          ((%i[strip downcase upcase].include?(node.name) && !node.arguments) ||
           (node.name==:delete && node.arguments&.arguments&.size==1 && Prism::StringNode===node.arguments.arguments.first))
      ids << "String##{node.name}"
      node=node.receiver
    end
    next unless Prism::CallNode===node && !node.block && !node.arguments
    if node.name==:to_s && node.call_operator=="." && !node.receiver.slice.include?("&.")
      ids << "to_s:"+node.receiver.slice
    elsif !node.receiver
      parent=plans.find { _1[:key]==[owner,kind,node.name.to_s] }
      next unless parent
      ids+=parent[:ids]+[owner+"#"+node.name.to_s]
    else
      next
    end
    plans << {key:r["key"],path:r["file"],line:r["line"],type:"::String",exit:call.slice,ids:ids.uniq}
  end
  break if plans.size==before
end
FileUtils.cp_r(prior,out)
changes=plans.reject { _1[:ids].include?(ENV["REVOKE"]) }
changes.each do |p|
  file=out+"/"+p[:path].delete_prefix("app/models/").sub(/\.rb$/,".rbs")
  text=File.read(file)
  owner,_,name=p[:key]
  decl=RBS::Parser.parse_signature(text).last.select { _1.name.to_s=="::"+owner }
  methods=decl.flat_map(&:members).grep(RBS::AST::Members::MethodDefinition).select { _1.kind.to_s==p[:key][1] && _1.name.to_s==name }
  if p[:key][1]=="instance" && methods.empty? && decl.flat_map(&:members).grep(RBS::AST::Members::Include).any? { _1.name.to_s=="::"+owner+"::_Record" }
    methods=RBS::Parser.parse_signature(text).last.select { _1.name.to_s=="::"+owner+"::_Record" }.flat_map(&:members).grep(RBS::AST::Members::MethodDefinition).select { _1.name.to_s==name }
  end
  raise unless methods.size==1 && methods.first.overloads.size==1
  loc=methods.first.overloads.first.method_type.type.return_type.location
  raise unless loc.source=="untyped"
  text[loc.start_pos...loc.end_pos]=p[:type]
  RBS::Parser.parse_signature(text)
  File.write(file,text)
end
File.write(out+".json",JSON.pretty_generate({boot:ledger["boot"],plans:,changes:,verified:false,rename:false,holds:holds,assumes:api ? ['closed host set and memo writes, stable prior signatures, ordinary Rails API lookup, no overrides, normal return only'] : map_mode ? ['same owner initialized receiver and stable array ivar; standard Array conversion/map, no block escapes, ordinary interpolation'] : hash_mode ? ['constant resolves to this frozen literal, stable constant binding and standard Hash freeze/fetch'] : chain ? ['prior conditional RBS and stable lookup, boolean ActiveRecord and nil equality including id'] : reader ? ['closed host set, standard generated readers, stable lookup, standard String parameterize and presence, AR and nil equality with boolean id comparison; normal return only'] : join ? ['stable boot associations and lookup, standard !, Digest and ActiveRecord update_column contracts; normal exits only'] : boolean ? ['standard Ruby and ActiveSupport dispatch, constants and boolean contracts; stable locals, no nonlocal exits bypassing expression; normal return only'] : ["standard to_s contract including nil, ordinary String operations, no overrides or alternate dispatch, normal return only"]}))
p changes.map { _1[:key] }
