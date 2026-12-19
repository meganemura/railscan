require_relative "normal_predicate"

class CopiedPredicate < NormalPredicate
  # Keep every rescue exit. No transfer of the instance-side return signature.
  def scan(n)
    return super unless Prism::RescueNode === n
    n.compact_child_nodes.each { scan(_1) }
  end

  def values(n)
    return super unless Prism::BeginNode === n
    return TOP if n.else_clause || n.ensure_clause
    out=values(n.statements)
    rescue_arm=n.rescue_clause
    while rescue_arm
      out=out | values(rescue_arm.statements)
      rescue_arm=rescue_arm.subsequent
    end
    out
  end
end

def copied_body(mod,name)
  rows=mod.body.body
  defs=rows.grep(Prism::DefNode).select { !_1.receiver && _1.name.to_s==name }
  copies=rows.grep(Prism::CallNode).select do |n|
    !n.receiver && !n.block && n.name==:module_function &&
      n.arguments&.arguments&.any? { |a| Prism::SymbolNode===a && a.unescaped==name }
  end
  return unless defs.one? && copies.one? && rows.index(defs.first)<rows.index(copies.first)
  return if rows.grep(Prism::DefNode).any? { _1.receiver && _1.name.to_s==name }
  [defs.first,copies.first]
end

if $PROGRAM_NAME==__FILE__
  root,saved,prior,index,out=ARGV
  raise if File.exist?(out)
  ledger=JSON.parse(File.read(index))
  boot="#{saved}/full/facts.json"
  raise unless Digest::SHA256.file(boot).hexdigest==ledger.fetch("boot")
  facts=JSON.parse(File.read(boot))
  targets=ledger["methods"].select { _1["cause"]=="definition missing" && _1["key"][1] }
  plans={}
  facts.dig("inputs","files").each do |path,sha|
    next unless path.end_with?(".rb") && File.file?("#{root}/#{path}")
    next unless File.read("#{root}/#{path}").include?("module_function")
    raise unless Digest::SHA256.file("#{root}/#{path}").hexdigest==sha
    tree=Prism.parse_file("#{root}/#{path}")
    raise path unless tree.success?
    tree.value.statements.body.grep(Prism::ModuleNode).each do |mod|
      next unless Prism::ConstantReadNode===mod.constant_path && mod.body
      owner="::#{mod.constant_path.slice}"
      targets.each do |m|
        key=m["key"]
        next unless key.first==owner
        name=key.last
        fn,copy=copied_body(mod,name)
        next unless fn
        proposal=CopiedPredicate.new(ENV.fetch("REVOKE","").split(",").map(&:to_sym)).derive(fn)
        next unless proposal
        raise if plans.key?(key)
        plans[key]=proposal.merge(path:,sha:,byte:fn.name_loc.start_offset,copy:copy.location.start_offset,
          self_type:"singleton(#{owner})",deps:["source:#{path}","contract:Module#module_function","lookup:singleton(#{owner}):#{name}"])
      end
    end
  end
  FileUtils.cp_r(prior,out)
  seen=[]
  Dir.glob("**/*.rbs",base:prior).each do |file|
    src=File.read("#{prior}/#{file}")
    next unless plans.keys.any? { |k| src.include?("def self.#{k.last}:") }
    changes=[]
    RBS::Parser.parse_signature(src).last.each do |decl|
      next unless decl.respond_to?(:members)
      decl.members.grep(RBS::AST::Members::MethodDefinition).each do |m|
        key=[decl.name.to_s,true,m.name.to_s]
        next unless m.kind==:singleton && plans.key?(key)
        raise unless m.overloads.one? && !seen.include?(key)
        loc=m.overloads.first.method_type.type.return_type.location
        raise unless loc.source=="untyped"
        changes << [loc.start_pos,plans.fetch(key)[:type]]
        seen << key
      end
    end
    changes.sort.reverse_each { |pos,type| src[pos,7]=type }
    RBS::Parser.parse_signature(src)
    File.write("#{out}/#{file}",src)
  end
  raise unless seen.size==plans.size
  File.write(out+".json",JSON.pretty_generate({verified:false,plans:plans.to_a,boot:ledger["boot"],
    assumptions:["stable Module#module_function and body at copy time, no subsequent singleton replacement",
      "recorded calls on singleton path obey normal contracts; unhandled exceptions escape"]}))
  p plans.keys
end
