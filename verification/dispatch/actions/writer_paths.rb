require "prism"
require "rbs"
require "digest"
require "json"
require "fileutils"

root,saved,prior,index,out=ARGV
raise if File.exist?(out)
ledger=JSON.parse(File.read(index))
boot="#{saved}/full/facts.json"
raise unless Digest::SHA256.file(boot).hexdigest==ledger.fetch("boot")
facts=JSON.parse(File.read(boot))
targets=ledger["methods"].select { _1["cause"]=="definition missing" }.to_h { [_1.fetch("key"),[]] }
facts.dig("inputs","files").each do |path,sha|
  next unless path.end_with?(".rb") && File.file?("#{root}/#{path}")
  raise path unless Digest::SHA256.file("#{root}/#{path}").hexdigest==sha
  tree=Prism.parse_file("#{root}/#{path}")
  raise path unless tree.success?
  walk=lambda do |node,owner,single|
    case node
    when Prism::ClassNode,Prism::ModuleNode
      next unless Prism::ConstantReadNode===node.constant_path
      walk.call(node.body,"#{owner}::#{node.constant_path.slice}",false)
    when Prism::SingletonClassNode
      walk.call(node.body,owner,true) if Prism::SelfNode===node.expression
    when Prism::ProgramNode,Prism::StatementsNode
      node.compact_child_nodes.each { walk.call(_1,owner,single) }
    when Prism::DefNode
      next if node.receiver && !(Prism::SelfNode===node.receiver)
      targets[[owner,single||!!node.receiver,node.name.to_s]]&.push({kind:"definition",path:,sha:,byte:node.name_loc.start_offset})
    when Prism::CallNode
      next unless !node.receiver && !node.block && [:attr_accessor,:attr_writer,:attr_reader].include?(node.name)
      (node.arguments&.arguments || []).grep(Prism::SymbolNode).each do |arg|
        names=[]
        names << [arg.unescaped,"reader"] unless node.name==:attr_writer
        names << [arg.unescaped+"=","writer"] unless node.name==:attr_reader
        names.each do |name,kind|
          targets[[owner,single,name]]&.push({kind:,path:,sha:,byte:arg.location.start_offset,macro:node.name})
        end
      end
    end
  end
  walk.call(tree.value,"",false)
end
table=facts.fetch("namespaces").to_h { ["::"+_1.fetch("name"),_1] }
plans={}
targets.each do |key,entries|
  next unless entries.one? && entries.first[:kind]=="writer"
  owner,single,name=key
  next if single
  ns=table.fetch(owner)
  defs=ns["defined_methods"].select { _1["name"]==name && !_1["singleton"] }
  next unless defs.one? && defs.first["parameters"]==[["req"]] && ns["prepends"].empty?
  entry=entries.first
  deps=["source:#{entry[:path]}","contract:Module##{entry[:macro]}","lookup:#{owner}:#{name}","hierarchy:#{owner}","body:#{owner}##{name}"]
  next if deps.include?(ENV["REVOKE"])
  plans[key]=entry.merge(deps:,visibility:defs.first["visibility"])
end
FileUtils.cp_r(prior,out)
seen=[]
Dir.glob("**/*.rbs",base:prior).each do |file|
  src=File.read("#{prior}/#{file}")
  next unless plans.keys.any? { |k| src.include?("def #{k.last}:") }
  edits=[]
  RBS::Parser.parse_signature(src).last.each do |decl|
    next unless decl.respond_to?(:members)
    decl.members.grep(RBS::AST::Members::MethodDefinition).each do |m|
      key=[decl.name.to_s,m.kind==:singleton,m.name.to_s]
      next unless plans.key?(key)
      raise key.inspect unless m.kind==:instance && m.overloads.one? && !seen.include?(key)
      loc=m.overloads.first.method_type.location
      raise loc.source unless loc.source=="(untyped) ?{ (?) -> untyped } -> untyped"
      edits << [loc.start_pos,loc.end_pos,"[Value] (Value) ?{ (?) -> untyped } -> Value"]
      seen << key
      plans[key][:file]=file
    end
  end
  edits.sort.reverse_each { |a,b,t| src[a...b]=t }
  RBS::Parser.parse_signature(src)
  File.write("#{out}/#{file}",src)
end
raise unless seen.size==plans.size
counts=targets.values.map { _1.one? ? _1.first[:kind] : _1.empty? ? "unknown" : "ambiguous" }.tally
puts [counts,plans.size].inspect
File.write(out+".json",JSON.pretty_generate({verified:false,boot:ledger["boot"],classification:targets.to_a,plans:plans.to_a,
  assumptions:["indexed definitions active, standard Module macros, no later replacement, no hidden alias or generated override","ordinary writer stores and returns input when normal; no inference for subsequent reads","rebuild on reload and unclassified changes"]}))
