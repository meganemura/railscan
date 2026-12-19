require_relative "forward_exit"

def input_category(fn,call,origins)
  arg=call.arguments.arguments.first
  if Prism::InstanceVariableReadNode===arg
    writes=all(fn,Prism::InstanceVariableWriteNode).select { _1.name==arg.name }
    return unless writes.one? && writes.first.location.end_offset<call.location.start_offset
    evidence=origins.find { _1["entry"]==fn.name.to_s }&.fetch("paths")
    return unless evidence&.one? && evidence.first["assignment"]==writes.first.slice
    if writes.first.value.slice=="find_comment"
      branch=fn.body.body.first
      return unless branch.predicate.slice=="!((#{writes.first.slice}) && #{arg.slice}.is_editable_by_user?(@user))" &&
        Prism::ReturnNode===branch.statements.body.last
    else
      return unless writes.first.value.name==:build
    end
    [evidence.first["source"],writes.first.slice]
  elsif Prism::LocalVariableReadNode===arg
    guard=all(fn,Prism::IfNode).find { |b| b.statements&.body&.include?(call) }
    return unless guard
    writes=all(guard.predicate,Prism::LocalVariableWriteNode)
    return unless writes.one? && writes.first.name==arg.name && guard.predicate.slice=="(#{writes.first.slice})" &&
      writes.first.value.name==:find_by && Prism::ConstantReadNode===writes.first.value.receiver
    [writes.first.value.receiver.slice,guard.predicate.slice]
  end
end

root,saved,after,prior,dest=ARGV
raise if File.exist?(dest)
facts=JSON.parse(File.read("#{saved}/full/facts.json"))
ledger=JSON.parse(File.read(after))
raise unless ledger["boot"]==Digest::SHA256.file("#{saved}/full/facts.json").hexdigest
off=ENV.fetch("REVOKE","").split(",")
FileUtils.cp_r(prior,dest)
trees=ledger.fetch("sources").to_h do |path,sha|
  src=File.binread("#{root}/#{path}")
  raise unless Digest::SHA256.hexdigest(src)==sha
  [path,Prism.parse(src).value]
end
rows=[]
ledger["result"].first["proof"]["calls"].each do |entry|
  tree=trees.fetch(entry["path"])
  methods=all(tree,Prism::DefNode)
  path="#{dest}/"+entry["path"].delete_prefix("app/controllers/").sub(/\.rb$/,".rbs")
  next unless File.file?(path)
  text=File.read(path)
  methods.each do |fn|
    next unless fn.parameters&.requireds&.one? && !fn.receiver
    formal=fn.parameters.requireds.first
    pattern=/^(  private def #{Regexp.escape(fn.name.to_s)}: \()untyped #{formal.name}\b/
    next unless text.match?(pattern)
    calls=all(tree,Prism::CallNode).select { _1.name==fn.name && !_1.receiver }
    next if calls.empty?
    evidence=calls.map do |call|
      caller=methods.find { all(_1,Prism::CallNode).include?(call) }
      next unless caller
      model,origin=input_category(caller,call,entry["origins"])
      next unless model
      {caller:caller.name,byte:call.message_loc.start_offset,model:,origin:}
    end
    next if evidence.include?(nil) || evidence.map { _1[:model] }.uniq.size!=1 || off.include?("private")
    type="::"+evidence.first[:model]
    text.sub!(pattern) { "#{$1}#{type} #{formal.name}" }
    rows<<{path:entry["path"],name:fn.name,byte:formal.location.start_offset,type:,evidence:}
  end
  RBS::Parser.parse_signature(text)
  File.write(path,text)
end
unless off.include?("class")
  sites=trees.flat_map do |path,tree|
    all(tree,Prism::CallNode).select { _1.name==:caches_page }.map do |site|
      raise if site.receiver || site.block
      owner=all(tree,Prism::ClassNode).find { _1.body.body.include?(site) }
      raise unless owner
      args=site.arguments.arguments
      options=Prism::KeywordHashNode===args.last
      positional=options ? args[0...-1] : args
      raise unless positional.all? { Prism::SymbolNode===_1 }
      if options
        raise unless args.last.elements.all? { Prism::AssocNode===_1 && Prism::SymbolNode===_1.key && Prism::LambdaNode===_1.value }
      end
      {path:,byte:site.message_loc.start_offset,owner:owner.constant_path.slice,options:,symbols:positional.map(&:unescaped)}
    end
  end
  raise unless sites.any? && sites.any? { _1[:options] }
  type="(::Symbol | ::Hash[::Symbol, ::Proc])"
  path="#{dest}/application_controller.rbs"
  text=File.read(path)
  raise unless text.sub!(/^(  def self.caches_page: \(\*)untyped actions/) { "#{$1}#{type} actions" }
  RBS::Parser.parse_signature(text)
  File.write(path,text)
  rows<<{name:"self.caches_page",type:,sites:}
end
p rows.map { [_1[:name],(_1[:sites]||_1[:evidence]).size] }
File.write(dest+".json",JSON.pretty_generate({rows:,verified:false,boot:ledger["boot"],input:Digest::SHA256.file(after).hexdigest,
  assumptions:ledger["assumptions"]+["no unindexed private, inherited or external callers; all class registrations resolve to wrapper",
    "standard find_by and build; no rebinding after positive guard; Ruby keyword hash reaches rest parameter"]}))
