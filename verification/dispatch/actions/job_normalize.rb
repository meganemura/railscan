require "prism"
require "rbs"
require "json"
require "digest"
require "fileutils"

# Conditional only: serialized jobs are restricted to indexed producers.
def collect_nodes(n,klass)
  out=[]
  n.breadth_first_search { |node| out << node if klass === node; false }
  out
end

def normalized_model(parent)
  hooks=collect_nodes(parent,Prism::CallNode).select { _1.name == :around_perform }
  return unless hooks.one? && hooks.first.block
  b=hooks.first.block
  job,cont=b.parameters.parameters.requireds.map(&:name)
  rows=b.body.body
  return unless rows.size == 5
  arg,assign,write,context,call=rows
  return unless arg.is_a?(Prism::LocalVariableWriteNode) && arg.value.slice == "#{job}.arguments[0]"
  return unless assign.is_a?(Prism::LocalVariableWriteNode)
  branch=assign.value
  return unless Prism::IfNode === branch && branch.predicate.slice == "#{arg.name}.is_a?(Integer)"
  return unless branch.subsequent&.statements&.slice == arg.name.to_s
  lookup=branch.statements.slice.match(/\A([A-Z]\w*)\.find\((\w+)\)\z/)
  return unless lookup && lookup[2] == arg.name.to_s
  return unless write.slice == "#{job}.arguments[0] = #{assign.name}" && call.slice == "#{cont}.call"
  return unless Prism::CallNode === context && !context.block
  [lookup[1],context.slice,write.location.start_offset,call.location.start_offset]
end

def scope_root(call)
  chain=[]
  while Prism::CallNode === call
    return if call.block || call.safe_navigation?
    chain.unshift(call.name.to_s)
    call=call.receiver
  end
  [call&.slice,chain]
end

root,saved,prior,out=ARGV
raise if File.exist?(out)
facts_path="#{saved}/full/facts.json"
facts=JSON.parse(File.read(facts_path))
boot=facts["namespaces"].to_h { [_1["name"],_1] }
models=facts["models"].to_h { [_1["name"],_1] }
trees={}
inputs={}
Dir.glob("{app,lib}/**/*.{rb,rake}",base:root).sort.each do |p|
  sha=Digest::SHA256.file("#{root}/#{p}").hexdigest
  pinned=facts.dig("inputs","files",p)
  raise p if pinned && pinned != sha
  inputs[p]=[sha,!!pinned]
  tree=Prism.parse_file("#{root}/#{p}")
  raise p unless tree.success?
  trees[p]=tree.value
end
classes={}
trees.each do |p,tree|
  next unless p.start_with?("app/jobs/","app/models/")
  tree.statements.body.grep(Prism::ClassNode).each do |n|
    name=n.constant_path.slice
    raise name if classes.key?(name)
    classes[name]=[p,n]
  end
end
proofs=[]
FileUtils.cp_r(prior,out)
classes.each do |name,(p,n)|
  next unless p.start_with?("app/jobs/") && boot[name]
  parent=boot[name]["superclass"]
  next unless classes[parent] && n.superclass&.slice == parent
  hook=normalized_model(classes[parent].last)
  next unless hook
  model=hook.first
  info=models.fetch(model)
  next unless info["primary_key"]=="id" && info["attributes"].any? { _1["name"]=="id" && _1["reads"]=="::Integer" && !_1["null"] }
  perform=n.body.body.grep(Prism::DefNode).select { _1.name==:perform && !_1.receiver }
  next unless perform.one? && perform.first.parameters&.requireds&.size == 1
  param=perform.first.parameters.requireds.first.name
  entries=[]
  scopes=[]
  invalid=false
  trees.each do |path,tree|
    sites=collect_nodes(tree,Prism::CallNode).select { _1.receiver&.slice == name }
    refs=collect_nodes(tree,Prism::ConstantReadNode).select { _1.name.to_s == name }
    invalid=true unless refs.size == sites.size + (p==path ? 1 : 0)
    sites.each do |site|
      args=site.arguments&.arguments || []
      unless site.name == :perform_later && args.one? && !site.block
        invalid=true
        next
      end
      pos=[path,site.location.start_offset,site.slice]
      if args.first.slice=="self" && classes.fetch(model).first==path &&
          classes.fetch(model).last.body.body.grep(Prism::DefNode).any? { !_1.receiver && _1.body&.slice == site.slice }
        entries << [*pos,"model"]
        next
      end
      loops=collect_nodes(tree,Prism::CallNode).select { |c| c.name==:find_each && c.block&.body&.slice==site.slice }
      unless loops.one? && args.first.slice=="#{loops.first.block.parameters.parameters.requireds.first.name}.id"
        invalid=true
        next
      end
      base,chain=scope_root(loops.first.receiver)
      unless base==model && chain.last=="select" && loops.first.receiver.arguments.arguments.map(&:slice).include?(":id")
        invalid=true
        next
      end
      chain.each do |link|
        next if %w[where select].include?(link) || info["scopes"].include?(link)
        defs=classes.fetch(model).last.body.body.grep(Prism::DefNode).select { _1.name.to_s==link && _1.receiver&.slice=="self" }
        unless defs.one? && defs.first.body.body.one? && scope_root(defs.first.body.body.first)==[nil,%w[left_outer_joins where distinct]]
          invalid=true
          next
        end
        scopes << [link,defs.first.body.slice]
      end
      entries << [*pos,"Integer",chain]
    end
  end
  next if invalid || entries.empty?
  file=p.sub("app/jobs/","").sub(/\.rb$/, ".rbs")
  src=File.read("#{prior}/#{file}")
  next unless src.sub!(/^(  def perform: \()untyped #{param}\b/) { "#{$1}::#{model} #{param}" }
  RBS::Parser.parse_signature(src)
  File.write("#{out}/#{file}",src)
  proofs << {name:,model:,parent:,hook:,param:,entries:,scopes:,file:,byte:perform.first.name_loc.start_offset}
end
p proofs.map { [_1[:name],_1[:model],_1[:entries].size] }
File.write(out+".json",JSON.pretty_generate({verified:false,inputs:,boot:Digest::SHA256.file(facts_path).hexdigest,proofs:,
  assumptions:["only indexed producers, no direct perform, external retries preserve schema","ordinary ActiveJob deserialization, callback chain preserves normalized argument before perform","other callbacks and context calls preserve argument; stable class lookup","record-preserving scope and find_each, find exceptions do not enter perform"]}))
