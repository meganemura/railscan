require "json"
require "digest"
require "prism"
require "rbs"
def nominal_input?(value)
  return false unless value
  return true if value.match?(/\A(?:::([A-Z]\w*::)*[A-Z]\w*|bool|nil)\z/)
  return false unless ENV["UNION_INPUTS"]=="1"
  node=RBS::Parser.parse_type(value,require_eof:true)
  node.is_a?(RBS::Types::Union) && node.types.all? { |member|
    member.is_a?(RBS::Types::Bases::Nil) || (member.is_a?(RBS::Types::ClassInstance) && member.args.empty? && member.name.absolute?)
  }
rescue RBS::ParsingError
  false
end
require "fileutils"

def position(path,loc)
  [path,loc.start_line,loc.start_column,loc.end_line,loc.end_column]
end

def checker(path)
  JSON.parse(File.read(path)).fetch("files").select { _1["kind"]=="ruby" }.flat_map do |file|
    raise unless file["status"]=="typed"
    file["calls"].map do |c|
      a,b=c.values_at("start","end")
      [[file["path"],a["line"],a["column"],b["line"],b["column"],c["method_name"]],c]
    end
  end.group_by(&:first).transform_values { _1.map(&:last) }
end

root,saved,prior,methods,run,out=ARGV
raise if File.exist?(out)
ledger=JSON.parse(File.read(methods))
boot="#{saved}/full/facts.json"
raise unless ledger["boot"]==Digest::SHA256.file(boot).hexdigest
facts=JSON.parse(File.read(boot))
meta=facts["namespaces"].flat_map do |n|
  n["defined_methods"].map { |m| [["::"+n["name"],m["singleton"],m["name"]],m] }
end.to_h
targets=ledger["methods"].select { _1["params"].value?(false) }
names=targets.map { _1["key"].last }.uniq
before,after=%w[before after].map { checker("#{run}/#{_1}.json") }
sources=JSON.parse(File.read("#{run}/sources.json"))
defs=Hash.new { |h,k| h[k]=[] }
calls=Hash.new { |h,k| h[k]=[] }
refs=Hash.new { |h,k| h[k]=[] }
sources.each do |path,sha|
  raise unless sha==facts.dig("inputs","files",path) && Digest::SHA256.file("#{root}/#{path}").hexdigest==sha
  tree=Prism.parse_file("#{root}/#{path}")
  raise unless tree.success?
  visit=lambda do |n,owner,single,lexical|
    case n
    when Prism::ClassNode,Prism::ModuleNode
      owner=owner && Prism::ConstantReadNode===n.constant_path ? "#{owner}::#{n.constant_path.slice}" : nil
      single=false
      lexical=nil
    when Prism::SingletonClassNode
      owner=nil unless Prism::SelfNode===n.expression
      single=true
      lexical=nil
    when Prism::DefNode
      lexical=nil
      if owner && (!n.receiver || Prism::SelfNode===n.receiver)
        key=[owner,single||!!n.receiver,n.name.to_s]
        defs[key] << [path,n]
        lexical=owner unless key[1]
      end
    when Prism::BlockNode,Prism::LambdaNode
      lexical=nil
    when Prism::CallNode
      name=n.name.to_s
      calls[name] << [[*position(path,n.location),name],n,lexical] if names.include?(name)
    when Prism::SymbolNode
      refs[n.unescaped] << position(path,n.location) if names.include?(n.unescaped)
    end
    n.compact_child_nodes.each { visit.call(_1,owner,single,lexical) }
  end
  visit.call(tree.value,"",false,nil)
end
outside={}
Dir.glob("{app,config,lib,test,spec,extras,script}/**/*",base:root).each do |path|
  next if sources.key?(path) || !path.match?(/\.(erb|rb|rake|haml|slim|builder|jbuilder)\z/) || !File.file?("#{root}/#{path}")
  content=File.binread("#{root}/#{path}")
  outside[path]=Digest::SHA256.hexdigest(content)
  names.each { |name| refs[name] << [path,"unindexed"] if content.include?(name) }
end
rows=[]
targets.each do |r|
  key=r["key"]
  owner,single,name=key
  target=owner+(single ? "." : "#")+name
  info=meta.fetch(key)
  edges=calls[name]
  visible=after.keys.select { _1.last==name }
  coverage=visible.sort==edges.map(&:first).sort && before.keys.select { _1.last==name }.sort==visible.sort
  direct=visible.select { |k| after[k].any? { |c| Array(c["method_decls"]).include?(target) } }
  r["params"].each do |param,known|
    next if known
    reasons=[]
    values=[]
    paths=[]
    reasons << "no direct entry" if direct.empty?
    reasons << "coverage gap" unless coverage
    reasons << "definition ambiguous" unless defs[key].one?
    reasons << "unindexed reference" if refs[name].any? { _1.last=="unindexed" }
    reasons << "symbol reference" if refs[name].any? { _1.last!="unindexed" }
    i=info["parameters"].index { _1[1]==param }
    reasons << "non-required or forwarding" unless i && info["parameters"].take(i+1).all? { _1.first=="req" }
    if reasons.empty?
      edges.each do |k,n,lexical|
        old=before.fetch(k)
        current=after.fetch(k)
        c=current.first
        unless old.one? && current.one? && c["kind"]=="typed" && c["method_decls"]&.one? &&
            old.first.values_at("kind","method_decls")==c.values_at("kind","method_decls")
          reasons << "open dispatch"
          next
        end
        next unless c["method_decls"]==[target]
        args=n.arguments&.arguments || []
        if args.size<=i || args.any? { Prism::SplatNode===_1 || Prism::ForwardingArgumentsNode===_1 } || c["arguments"].size<=i
          reasons << "argument mapping"
          next
        end
        val=c.dig("arguments",i,"type")
        if val=="self" && Prism::SelfNode===args[i] && lexical && meta.keys.any? { _1.first==lexical }
          val=lexical
        end
        unless nominal_input?(val)
          reasons << "unknown or compound input"
          next
        end
        values << val
        paths << [k,position(k[0],args[i].location),c["receiver_type"],val]
      end
      reasons << "missing edge" if paths.empty? && reasons.empty?
    end
    visibility=info["visibility"]
    reasons << "external entry" if reasons.empty? && visibility!="private" && ENV["ASSUME_CLOSED"]!="1"
    reasons << "revoked" if (ENV.fetch("REVOKE","").split(",") & [target,"#{target}@#{param}"]).any?
    rows << {key:,target:,param:,index:i,visibility:,reasons:reasons.uniq,paths:,references:refs[name],
      definition:defs[key].map { |p,n| [p,n.name_loc.start_offset] },
      type:reasons.empty? ? values.uniq.sort.join(" | ") : nil}
  end
end
FileUtils.cp_r(prior,out)
plans=rows.select { _1[:type] }
seen=[]
Dir.glob("**/*.rbs",base:prior).each do |path|
  file="#{prior}/#{path}"
  raise unless ledger["signatures"].fetch(path)==Digest::SHA256.file(file).hexdigest
  src=File.read(file)
  next unless plans.any? { src.include?(_1[:key].last+":") }
  edits=[]
  RBS::Parser.parse_signature(src).last.each do |decl|
    next unless decl.respond_to?(:members)
    decl.members.grep(RBS::AST::Members::MethodDefinition).each do |m|
      plans.select { _1[:key]==[decl.name.to_s,m.kind==:singleton,m.name.to_s] }.each do |plan|
        raise unless m.overloads.one? && !seen.include?(plan)
        arg=m.overloads.first.method_type.type.required_positionals.fetch(plan[:index])
        raise plan.inspect unless arg.name.to_s==plan[:param] && arg.type.to_s=="untyped"
        edits << [arg.type.location.start_pos,plan[:type]]
        seen << plan
      end
    end
  end
  edits.sort.reverse_each { |pos,t| src[pos,7]=t }
  RBS::Parser.parse_signature(src)
  File.write("#{out}/#{path}",src)
end
raise unless plans.size==seen.size
File.write(out+".json",JSON.generate({verified:false,boot:ledger["boot"],sources:,outside:,rows:,assumptions:[
  "all producers indexed, no additional runtime, template, override, send, alias or callback entries",
  "checker declarations and argument types hold, ordinary lexical self, closed public API only when explicitly enabled",
  "rebuild on source set or selector changes, argument evidence, hierarchy, mixin, visibility or reload"]}))
p rows.map { _1[:reasons].first || "candidate" }.tally
p plans.map { _1.values_at(:target,:param,:type) }
