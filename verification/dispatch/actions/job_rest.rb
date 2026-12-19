require_relative "cache_store_paths"
root,prior,index,out,facts=ARGV
raise if File.exist?(out)
data=JSON.parse(File.read(prior+"-methods.json"))
ledger=JSON.parse(File.read(index))
raise unless ledger["boot"]==data["boot"]
table=data["methods"].to_h { [_1["key"],_1] }
models={}
if facts
  raise unless Digest::SHA256.file(facts).hexdigest==data["boot"]
  models=JSON.parse(File.read(facts)).fetch("models").to_h { [_1["name"],_1] }
end
def association(models,owner,name)
  matches=models.fetch(owner).fetch("associations").select { _1["name"]==name.to_s }
  return unless matches.size==1
  a=matches.first
  a if a["macro"]=="has_many" && a["collection"] && !a["held"] && a["extensions"]==[]
end
def auth_evidence(root,tree,scope)
  cl=tree.statements.body.grep(Prism::ClassNode).find { _1.body.body.include?(scope) }
  return unless cl&.superclass&.slice=="ApplicationController" && cl.body.body.any? { _1.slice=="before_action :require_logged_in_user" }
  paths=%w[app/controllers/application_controller.rb app/controllers/concerns/authenticatable.rb]
  base,auth=paths.map { File.read("#{root}/#{_1}") }
  return unless Prism.parse(base).value.statements.body.first.body.body.any? { _1.slice=="include Authenticatable" }
  mod=Prism.parse(auth).value.statements.body.first
  return unless mod.constant_path.slice=="Authenticatable"
  return unless mod.body.body.any? { _1.slice.match?(/\Aincluded do\s+before_action :authenticate_user\s+end\z/) }
  defs=mod.body.body.grep(Prism::DefNode)
  set=defs.find { _1.name==:authenticate_user }
  gate=defs.find { _1.name==:require_logged_in_user }
  return unless set&.slice&.include?("user = User.find_by(") && set.slice.include?("@user = user") && gate&.slice&.include?("if @user")
  {sources:paths.zip([base,auth].map { Digest::SHA256.hexdigest(_1) }),lines:[set.location.start_line,gate.location.start_line]}
end
plans=[]
holds=[]
files=ledger["rows"].group_by { _1["site"].first }
Dir.glob("app/jobs/*.rb",base:root).each do |path|
  src=File.read("#{root}/#{path}")
  cl=Prism.parse(src).value.statements.body.first
  next unless Prism::ClassNode===cl
  owner="::"+cl.constant_path.slice
  fn=cl.body&.body&.grep(Prism::DefNode)&.find { _1.name==:perform }
  next unless fn&.parameters&.rest && fn.body.body.one?
  rest=fn.parameters.rest.name.to_s
  each=fn.body.body.first
  next unless Prism::CallNode===each && each.name==:each && each.receiver.slice==rest && Prism::BlockNode===each.block
  next if each.slice.match?(/\b(break|return|throw)\b/)
  rows=ledger["rows"].select { _1["receiver"]=="singleton(#{owner})" && %w[perform_later perform_now].include?(_1["site"].last) }
  next if rows.empty?
  origins=rows.map do |r|
    file,sha,pos,stop,name=r["site"]
    next unless r["candidates"]==["::ActiveJob::Enqueuing::ClassMethods#perform_later"]
    text=File.read("#{root}/#{file}")
    raise unless Digest::SHA256.hexdigest(text)==sha
    tree=Prism.parse(text).value
    matches=lambda do |n,s|
      l=n.location
      [l.start_line,l.start_column,l.end_line,l.end_column]==s[2].values_at("line","column")+s[3].values_at("line","column")
    end
    call=AssociationGuard.nodes(tree,Prism::CallNode).find { matches.call(_1,r["site"]) && _1.name.to_s==name }
    next unless call && call.arguments.arguments.one?
    arg=call.arguments.arguments.first
    next unless Prism::InstanceVariableReadNode===arg
    scope=AssociationGuard.nodes(tree,Prism::DefNode).find { _1.location.start_offset<call.location.start_offset && _1.location.end_offset>call.location.end_offset }
    next unless scope
    writes=AssociationGuard.nodes(scope,Prism::InstanceVariableWriteNode).select { _1.name==arg.name }
    next unless writes.one? && writes.first.location.end_offset<call.location.start_offset
    write=writes.first
    rhs=files[file].select { matches.call(write.value,_1["site"]) }
    next unless rhs.one?
    type=rhs.first["original"]
    model=type[/\A\((::\w+) & \1::_Unsaved\)\z/,1] if scope.body.body.include?(write)
    if type.match?(/\A\(::\w+ \| nil\)\z/)
      guard=scope.body.body.first
      next unless Prism::IfNode===guard && guard.predicate.slice.start_with?("!((#{write.slice}) && ") && Prism::ReturnNode===guard.statements.body.first
      model=type.split.first.delete_prefix("(")
    end
    chain=nil
    if type=="untyped" && facts && scope.body.body[1]==write
      local=scope.body.body.first
      new_call=write.value
      if Prism::LocalVariableWriteNode===local && Prism::CallNode===new_call && new_call.name==:new &&
          new_call.receiver.is_a?(Prism::CallNode) && new_call.receiver.receiver&.slice==local.name.to_s &&
          local.value.is_a?(Prism::CallNode) && local.value.name==:find && local.value.receiver.is_a?(Prism::CallNode) &&
          local.value.receiver.receiver&.slice=="@user" && text.include?("before_action :require_logged_in_user")
        a=association(models,"User",local.value.receiver.name)
        b=a && association(models,a["model"],new_call.receiver.name)
        if b && models.key?(b["model"]) && (auth=auth_evidence(root,tree,scope))
          model="::"+b["model"]
          chain=[local.slice,write.slice,a,b,auth]
        end
      end
    end
    {site:r["site"],chain:,rhs:rhs.first["site"],type:,model:}
  end
  types=origins.compact.map { _1[:model] }.uniq
  unless origins.all? && types.size==1 && types.first
    holds << [owner,origins,"open assignment or nonuniform model"]
    next
  end
  key=[owner,false,"perform"]
  ids=["GlobalID",owner+":entries",owner+":ivar"]
  if origins.any? { _1[:chain] }
    ids+=["authenticated User","stable associations","scalar find","collection new","permitted attributes"]
  end
  proof={origins:,path:,sha:Digest::SHA256.hexdigest(src)}
  plans << proof.merge(change:[key,rest,types.first],ids:)
  plans << proof.merge(change:[key,nil,"::Array[#{types.first}]"],ids:ids+["Array#each"])
end
changes=plans.reject { _1[:ids].include?(ENV["REVOKE"]) }.map { _1[:change] }
FileUtils.cp_r(prior,out)
SlotPatch.apply(prior,out,data,table,changes)
File.write(out+"-methods.json",JSON.generate(data))
File.write(out+".json",JSON.pretty_generate({plans:,holds:,changes:,boot:data["boot"],verified:false,rename:false,
  assumptions:["where association evidence used, authenticated @user is User, scalar find, standard collection new with permitted attributes, no extensions or reload","only enumerated job entries, stable assignments and callback arguments, successful persisted GlobalID round trip","ordinary Array#each, no rest mutation or nonlocal exit; conditional perform body only"]}))
p changes,holds.map(&:first)
