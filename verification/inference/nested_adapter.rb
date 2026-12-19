# frozen_string_literal: true
require_relative "adapter_backflow"

module NestedAdapter
  module_function
  def strings(arg)
    return unless Prism::KeywordHashNode === arg && arg.elements.any?
    return unless arg.elements.all? { Prism::AssocNode === _1 && Prism::StringNode === _1.key && Prism::StringNode === _1.value }
    "::Hash[::String, ::String]"
  end
  def options(hash,param,domain,path,indexes)
    return unless Prism::KeywordHashNode === hash
    types = []
    deps = []
    hash.elements.each do |pair|
      n = pair.value
      if Prism::AssocSplatNode === pair
        return unless Prism::CallNode === n && !n.receiver && !n.arguments
        w = ShortExits.witness(n,path,indexes) or return
        type = RBS::Parser.parse_type(w[:call].fetch("return_type"))
        return unless RBS::Types::Record === type && type.fields.keys.all?(Symbol)
        type.fields.each_value { |v| types.concat(v.is_a?(RBS::Types::Union) ? v.types.map(&:to_s) : [v.to_s]) }
        deps << w
      elsif Prism::AssocNode === pair && Prism::SymbolNode === pair.key
        case n
        when Prism::TrueNode then types << "true"
        when Prism::LocalVariableReadNode
          return unless n.name==param
          types << domain
        else return
        end
      else return
      end
    end
    return if types.empty? || types.any? { _1.include?("untyped") }
    [types.uniq,deps]
  end
end

if $PROGRAM_NAME==__FILE__
  app,root,input,a,b,out = ARGV
  raise if File.exist?(out)
  d = JSON.parse(File.read(input))
  idx = [a,b].map { ShortExits.index(_1) }
  files = d.fetch("factory_scan").to_h do |p,h|
    s = File.read(File.join(app,p))
    raise unless Digest::SHA256.hexdigest(s)==h
    [p,s]
  end
  rows = d["evidence"]
  rows.dup.each do |parent|
    o = parent["origin"]
    next unless o.is_a?(Hash) && o["held"] && o["sites"]&.one?
    path,dispatch = o["sites"].first
    next unless dispatch.is_a?(Hash) && dispatch["block_end"]
    cls = Prism.parse(files.fetch(path)).value.statements.body.grep(Prism::ClassNode).fetch(0)
    fn = cls.body.body.grep(Prism::DefNode).find { |f| f.body&.breadth_first_search { |n| Prism::CallNode === n && n.location.end_offset==dispatch["block_end"] } }
    next unless fn && fn.parameters.requireds.one?
    call = fn.body.body.find { |n| Prism::CallNode === n && n.location.end_offset==dispatch["block_end"] }
    next unless call && call.block.body.body.one?
    inner = call.block.body.body.first
    next unless Prism::CallNode === inner && inner.receiver&.slice==call.block.parameters.parameters.requireds.first.name.to_s
    hit = AdapterBackflow.dispatch(inner,path,idx) or next
    owner = parent["key"].first
    next unless hit[:call]["method_decls"]==["::#{owner}##{inner.name}"]
    next unless files.values.sum { _1.scan(/\b#{inner.name}\b/).size }==2
    child = rows.find { _1["key"]==[owner,"instance",inner.name.to_s] } or next
    hash = NestedAdapter.strings(inner.arguments.arguments.last) or next
    param = fn.parameters.requireds.first.name
    next if fn.body.breadth_first_search { |n| n.respond_to?(:name) && n.name==param && n.type.to_s.start_with?("local_variable") && !n.is_a?(Prism::LocalVariableReadNode) }
    decl = rows.find { _1["key"]==[cls.constant_path.slice,"instance",fn.name.to_s] }
    next unless decl && decl["after"].include?("(::String #{param})")
    types,deps = NestedAdapter.options(call.arguments.arguments.last,param,"::String",path,idx)
    next unless types
    file = AdapterYield.rel(owner)
    sig = File.read(File.join(root,file))
    [parent,child].each do |prior|
      before = prior["after"]
      raise unless sig.lines.map(&:chomp).include?(before)
      after = if prior==parent
        before.sub("**untyped ","**(#{types.join(' | ')}) ")
      else
        raise unless before.match?(/\(untyped \w+, untyped \w+\) /)
        before.sub(", untyped ",", #{hash} ")
      end
      next if after==before
      sig = sig.sub(before){ after }
      rows.delete(prior)
      rows << {"key"=>prior["key"],"boot"=>d["boot"],"before"=>before,"after"=>after,"verified"=>false,
        "origin"=>{prior:,path:,hit:,types:,deps:,parameter:decl["key"],assumes:"Only closed adapter calls and ordinary positional conversion of final hash without keyword parameters. No reflection or redefinition. Revoke on block capture, parameter, record, writer or call set change."}}
      puts after
    end
    RBS::Parser.parse_signature(sig)
    FileUtils.mkdir_p(File.dirname(File.join(out,file)))
    File.write(File.join(out,file),sig)
  end
  File.write(out+".json",JSON.generate(d))
end
