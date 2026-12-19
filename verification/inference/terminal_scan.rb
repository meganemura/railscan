# frozen_string_literal: true
require_relative "block_instantiation"
require_relative "adapter_yield"

module TerminalScan
  module_function
  def string?(v)
    case v
    when Prism::StringNode,Prism::InterpolatedStringNode then true
    when Prism::CallNode
      v.name==:to_json && !v.block && !v.arguments && !v.safe_navigation? &&
        (Prism::ArrayNode === v.receiver || Prism::HashNode === v.receiver)
    else false
    end
  end

  def literal_keys(tree,send,arg)
    return unless Prism::LocalVariableReadNode === arg && arg.depth.zero?
    loop_call = tree.breadth_first_search do |c|
      Prism::CallNode === c && c.name==:each && !c.arguments && Prism::ArrayNode === c.receiver &&
        Prism::BlockNode === c.block && c.block.body.body.first==send
    end
    return unless loop_call
    params = loop_call.block.parameters.parameters
    return unless params.requireds.one? && params.requireds.first.name==arg.name
    loop_call.receiver.elements.flat_map do |h|
      return unless Prism::HashNode === h
      h.elements.map do |a|
        return unless Prism::AssocNode === a && Prism::SymbolNode === a.key
        a.key.unescaped
      end
    end.uniq
  end

  def inspect_site(tree,call,names)
    return if call.receiver || call.block
    args = call.arguments&.arguments
    return unless args&.size==2 && Prism::KeywordHashNode === args.last
    seen = []
    args.last.elements.each do |a|
      if Prism::AssocSplatNode === a
        keys = literal_keys(tree,call,a.value) or return
        return unless (keys & names).empty?
        seen << keys
      else
        return unless Prism::AssocNode === a && Prism::SymbolNode === a.key
        next unless names.include?(a.key.unescaped)
        return unless string?(a.value)
        seen << a.key.unescaped
      end
    end
    [call.location.start_offset,seen]
  end
end

if $PROGRAM_NAME==__FILE__
  app,root,input,summary,path,producer,out = ARGV
  raise if File.exist?(out)
  d = JSON.parse(File.read(input))
  state = JSON.parse(File.read(summary))
  raise unless d["boot"]==state["boot"]
  owner,method = state["pending"].split("#")
  files = d.fetch("factory_scan").to_h do |p,h|
    s = File.read(File.join(app,p))
    raise unless Digest::SHA256.hexdigest(s)==h
    [p,s]
  end
  src = files.fetch(path)
  root_node = Prism.parse(src).value
  fn = root_node.breadth_first_search { |n| Prism::DefNode === n && n.name.to_s==producer }
  names = fn.parameters.keywords.map { _1.name.to_s }
  raise unless names.size==2 && Prism::StringNode === fn.parameters.keywords.first.value &&
    Prism::NilNode === fn.parameters.keywords.last.value
  write = fn.body.body.first
  raise unless fn.body.body.one? && Prism::CallNode === write && write.name==:[]=
  tuple = write.arguments.arguments.last
  raise unless Prism::ArrayNode === tuple && tuple.elements.size==2 && tuple.elements.first.slice==names.first
  rhs = tuple.elements.last
  raise unless Prism::OrNode === rhs && rhs.left.slice==names.last && TerminalScan.string?(rhs.right)
  field = write.receiver.name
  inner = state["entries"].last
  fetcher = root_node.breadth_first_search { |n| Prism::DefNode === n && n.name.to_s==d["evidence"].find { |e|
    e["key"].first==inner["receiver"] && e["after"].include?("(::#{owner}) -> Result") }["key"].last }
  raise unless fetcher.body.body.size==2 && fetcher.body.body.first.slice.start_with?("#{names.join(', ')} = #{field}.fetch(") &&
    fetcher.body.body.first.slice.end_with?('{ [ "404", "" ] }') &&
    fetcher.body.body.last.slice=="yield #{owner.split('::').last}.new(#{names.join(', ')})"
  sites = []
  files.each do |p,s|
    next unless s.match?(/\b#{producer}\b/)
    raise p unless p.end_with?(".rb")
    tree = Prism.parse(s)
    raise p unless tree.success?
    nodes = [tree.value]
    nodes.each { nodes.concat(_1.compact_child_nodes) }
    nodes.grep(Prism::CallNode).select { _1.name.to_s==producer }.each do |call|
      site = TerminalScan.inspect_site(tree.value,call,names) or raise "#{p}:#{call.location.start_line}"
      sites << [p,site]
    end
  end
  raise if sites.empty?
  terminal = root_node.breadth_first_search { |n| Prism::DefNode === n && n.name.to_s==method }
  raise unless terminal.body.slice=="#{names.last}.scan(/.{1,1024}/m).each { yield it }"
  result = "::Array[::String]"
  exits = BlockInstantiation.instantiate(state["entries"].map { _1.transform_keys(&:to_sym) },result) or raise
  file = AdapterYield.rel(owner)
  sig = File.read(File.join(root,file))
  before = sig.lines.map(&:chomp).grep(/^  def #{method}: \(\) \?\{ \(\?\) -> untyped \} -> untyped$/).fetch(0)
  after = before.sub("(?) -> untyped } -> untyped","(::String) -> untyped } -> #{result}")
  sig = sig.sub(before){ after }
  RBS::Parser.parse_signature(sig)
  key = [owner,"instance",method]
  raise if d["evidence"].any? { _1["key"]==key }
  d["evidence"] << {"key"=>key,"boot"=>d["boot"],"before"=>before,"after"=>after,"verified"=>false,
    "origin"=>{state:,path:,sites:,exits:,tuple:tuple.location.start_offset,terminal:terminal.location.start_offset,
      assumes:"Only these setup calls and one map writer; no aliases mutating stored tuples or Struct fields, standard JSON strings, standard scan without captures and ordinary each. Revoke on input set, writer, provider, capture or nonlocal exit changes. No production-only owner inference."}}
  FileUtils.mkdir_p(File.dirname(File.join(out,file)))
  File.write(File.join(out,file),sig)
  File.write(out+".json",JSON.generate(d))
  p [sites.size,after,exits]
end
