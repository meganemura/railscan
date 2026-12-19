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
parents=JSON.parse(File.read(prior+".json"))
raise unless parents["boot"]==ledger["boot"]
holds=[]
def nodes(n)
  all=[n]
  all.each { all.concat(_1.compact_child_nodes) }
end
rows.select { _1["after"]=="unknown_return" }.sort_by { |x| %w[execute_sql_with_binds create_in_search_index remove_from_search_index update_in_search_index reindex].index(x["key"].last) || 5 }.each do |r|
  owner,kind,name=r["key"]
  path=r["file"]
  src=File.read("#{root}/#{path}")
  sha=Digest::SHA256.hexdigest(src)
  raise unless sha==facts["inputs"]["files"].fetch(path)
  fn=nodes(Prism.parse(src).value).find { Prism::DefNode===_1 && _1.location.start_line==r["line"] && _1.name.to_s==name }
  next unless fn && Prism::StatementsNode===fn.body
  outer=fn.body.body.last
  tx=Prism::CallNode===outer && outer.name==:transaction
  if tx && (!outer.receiver.nil? || !outer.block.is_a?(Prism::BlockNode) || !outer.block.body.is_a?(Prism::StatementsNode) ||
      nodes(fn.body).any? { %i[return_node break_node next_node redo_node retry_node].include?(_1.type) })
    holds << r["key"]
    next
  end
  tail=tx ? outer.block.body.body.last : outer
  branch=Prism::IfNode===tail || Prism::UnlessNode===tail
  if branch
    next if Prism::IfNode===tail && tail.subsequent
    next if Prism::UnlessNode===tail && tail.else_clause
    tail=tail.statements.body.last
  end
  hosts=mods.key?(owner) ? [owner] : ledger["orders"].select { !_1["single"] && _1["ok"] && _1["chain"].include?(owner) }.map { _1["host"] }
  next if hosts.empty?
  ids=[sha,owner+":lookup",*hosts.map { _1+":host" }]
  ids+=["ActiveRecord#transaction","Rollback=>nil"] if tx
  type=nil
  if tx && Prism::CallNode===tail
    case tail.name
    when :update!
      if tail.receiver.nil?
        type="bool?"
        ids << "ActiveRecord#update!"
      end
    when :update_all
      if tail.receiver.slice.start_with?("self.class.unbound.where(")
        type="::Integer?"
        ids+=["Relation#update_all","Relation#where","unbound"]
      end
    when :revoke_families
      parent=parents["changes"].find { _1["key"]==[tail.receiver.slice,"singleton",tail.name.to_s] }
      if parent && parent["type"]=="::Integer"
        ids+=parent["ids"]
        type="::Integer?"
      end
    end
  end
  if tx && tail.slice=="[ refresh_token.issue_access_token!, refresh_token ]"
    writes=nodes(fn.body).grep(Prism::LocalVariableWriteNode).select { _1.name==:refresh_token }
    next unless writes.size==1 && writes.first.value.slice.start_with?("Oauth::RefreshToken.generate!(")
    sig=File.read(prior+"/oauth/refresh_token.rbs")
    next unless sig.match?(/^  def self\.generate!: .* -> ::Oauth::RefreshToken$/) && sig.match?(/^  def issue_access_token!: .* -> ::Oauth::AccessToken$/)
    ids+=["RefreshToken.generate!","RefreshToken#issue_access_token!",Digest::SHA256.hexdigest(sig)]
    type="[::Oauth::AccessToken, ::Oauth::RefreshToken]?"
  end
  if owner=="Leaf::Searchable"
    chain=%w[execute_sql_with_binds create_in_search_index update_in_search_index reindex]
    parent={"create_in_search_index"=>chain[0],"remove_from_search_index"=>chain[0],"update_in_search_index"=>chain[1],"reindex"=>chain[2]}[name]
    if name==chain[0] && tail.slice=="self.class.connection.raw_connection.changes.nonzero?"
      ids+=["SQLite#changes","Integer#nonzero?"]
      type="::Integer?"
    elsif parent && Prism::CallNode===tail && tail.name.to_s==parent && !tail.receiver
      dep=plans.find { _1[:key]==[owner,kind,parent] }
      edge=ledger["rows"].find { _1["owner"]==owner && _1["name"]==name }&.fetch("edges")&.find { _1["site"].last==parent }
      same_self=tx && edge && edge["hold"]==["block self"] && edge["site"][1,2]==[tail.location.start_line,tail.location.start_column] && nodes(outer.block.body).grep(Prism::BlockNode).empty?
      ids << "transaction yields preserving self" if same_self
      if dep && edge && (edge["hold"].empty? || same_self) && edge["candidates"]==[owner]
        ids+=dep[:ids]
        type=dep[:type]
      else
        next
      end
    end
  end
  next unless type
  plans << {key:r["key"],hosts:,path:,line:r["line"],exit:tail.slice,tx:,branch:,type:,ids:ids.uniq}
end
# Propagate from an established exit only across a unique direct same-owner
# body. A recursive component without a seed never enters the worklist.
loop do
  size=plans.size
  rows.each do |r|
    owner,kind,name=r["key"]
    next unless r["after"]=="unknown_return" && r["call"] && mods.key?(owner) && kind=="instance"
    next if plans.any? { _1[:key]==r["key"] }
    parent=plans.find { _1[:key]==[owner,kind,r["call"]] }
    next unless parent && parent[:path]==r["file"]
    src=File.read("#{root}/#{r["file"]}")
    defs=nodes(Prism.parse(src).value).grep(Prism::DefNode)
    fn=defs.find { _1.location.start_line==r["line"] }
    next unless fn && !fn.receiver && Prism::StatementsNode===fn.body && fn.body.body.size==1
    call=fn.body.body.first
    next unless Prism::CallNode===call && !call.receiver && !call.block && call.name.to_s==r["call"]
    next unless defs.count { _1.name==call.name }==1
    next if nodes(call).any? { Prism::ReturnNode===_1 }
    plans << {key:r["key"],hosts:[owner],path:r["file"],line:r["line"],exit:call.slice,
      parent:parent[:key],type:parent[:type],ids:parent[:ids]+[owner+"#"+r["call"]]}
  end
  break if plans.size==size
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
File.write(out+".json",JSON.pretty_generate({holds:,boot:ledger["boot"],plans:,changes:,verified:false,rename:false,assumes:["ordinary transaction returns block result or nil on swallowed rollback; other exceptions propagate; stable lookup and model signatures, SQLite adapter, no injected nonlocal exits"]}))
p changes.map { _1[:key] }
