# frozen_string_literal: true
require_relative "adapter_backflow"

module TapStorage
  module_function
  def edge(owner,path,node,indexes,interfaces={})
    hit = ShortExits.witness(node,path,indexes) or return
    call = hit[:call]
    recv = call["receiver_type"]
    if recv!="::"+owner && interfaces.key?(recv) && call["method_decls"]==[recv+"::_Record#"+node.name.to_s]
      return :other
    end
    return :other if call["receiver_type"]!="::"+owner && call["receiver_type"].match?(/\A::[\w:]+\z/) &&
      call["method_decls"].one? && call["method_decls"].first==call["receiver_type"]+"#"+node.name.to_s
    return unless call["receiver_type"]=="::"+owner && call["method_decls"]==["::#{owner}##{node.name}"]
    return unless Prism::ItLocalVariableReadNode === node.receiver && node.arguments&.arguments&.one?
    read = node.arguments.arguments.first
    return unless Prism::LocalVariableReadNode === read && read.depth==1
    hit
  end

  def producer(fn,node)
    return unless Prism::StatementsNode === fn.body && fn.body.body.size==2
    assign,tap = fn.body.body
    return unless Prism::LocalVariableWriteNode === assign && Prism::CallNode === assign.value
    return unless Prism::CallNode === tap && tap.name==:tap && !tap.arguments && Prism::BlockNode === tap.block &&
      Prism::ItParametersNode === tap.block.parameters && tap.block.body.body==[node]
    return unless node.arguments.arguments.first.name==assign.name
    return if tap.receiver.breadth_first_search { |x| x.respond_to?(:name) && x.name==assign.name &&
      x.type.to_s.start_with?("local_variable") && !x.is_a?(Prism::LocalVariableReadNode) }
    [assign.value,tap]
  end
end

if $PROGRAM_NAME==__FILE__
  app,root,input,a,b,out = ARGV
  raise if File.exist?(out)
  indexes = [a,b].map { ShortExits.index(_1) }
  d = JSON.parse(File.read(input))
  rows = d["evidence"]
  writers = rows.select { _1["after"].include?("[Value] (Value) ?{ (?) -> untyped } -> Value") }
  keys = writers.map { _1["key"].last }
  files = {}
  grouped = Hash.new { |h,k| h[k]=[] }
  d.fetch("factory_scan").each do |p,h|
    s = files[p] = File.read(File.join(app,p))
    raise unless Digest::SHA256.hexdigest(s)==h
    next unless p.end_with?(".rb") && keys.any? { s.include?(_1.chop) }
    tree = Prism.parse(s)
    raise unless tree.success?
    nodes = [tree.value]
    nodes.each { nodes.concat(_1.compact_child_nodes) }
    nodes.grep(Prism::CallNode).each do |node|
      next unless keys.include?(node.name.to_s)
      fn = nodes.grep(Prism::DefNode).find { |f| f.body&.breadth_first_search { _1==node } }
      grouped[node.name.to_s] << [p,node,fn]
    end
  end
  interfaces = {}
  # The direct-only arm replays the earlier exact-owner experiment.
  writers.each do |writer|
    owner = writer["key"].first
    file = File.join(root,AdapterYield.rel(owner))
    s = File.read(file)
    next unless s.lines[1].split[1]=="::"+owner && s.split(/^end$/,2).first.lines.map(&:chomp).include?("  include ::#{owner}::_Record")
    section = s.split(/^interface ::#{owner}::_Record$/,2)[1]
    next unless section && section.split(/^end$/,2).first.lines.map(&:chomp).include?(writer["after"])
    next if ENV["DIRECT_OWNER_ONLY"]
    interfaces["::"+owner] = Digest::SHA256.hexdigest(s)
  end
  writers.each do |writer|
    owner,kind,name = writer["key"]
    key = [owner,kind,name.chop]
    next if rows.any? { _1["key"]==key }
    next if files.any? { |p,s| s.match?(/@#{name.chop}\b|\b#{name.chop}:/) || (!p.end_with?(".rb") && s.match?(/\b#{name.chop}\s*=[^=]/)) }
    sites = []
    valid = grouped[name].all? do |path,node,fn|
      edge = TapStorage.edge(owner,path,node,indexes,interfaces)
      next true if edge==:other
      next false unless edge && fn
      source,tap = TapStorage.producer(fn,node)
      next false unless tap
      value = ShortExits.witness(source,path,indexes)
      target = AdapterBackflow.dispatch(tap,path,indexes)
      next false unless value && target && target[:call]["method_decls"]==["::Kernel#tap"] &&
        target[:call]["receiver_type"]=="::"+owner && value[:call]["return_type"]=="::String"
      sites << [path,edge,value,target]
      true
    end
    next unless valid && sites.any?
    file = AdapterYield.rel(owner)
    dst = File.join(out,file)
    sig = File.read(File.exist?(dst) ? dst : File.join(root,file))
    before = sig.lines.map(&:chomp).grep(/^  def #{key.last}: \(\).* -> untyped$/).first or next
    after = before.delete_suffix("untyped")+"::String?"
    puts [owner,after].join(" ")
    sig = sig.sub(before){after}
    RBS::Parser.parse_signature(sig)
    FileUtils.mkdir_p(File.dirname(dst))
    File.write(dst,sig)
    rows << {"key"=>key,"boot"=>d["boot"],"before"=>before,"after"=>after,"verified"=>false,
      "origin"=>{sites:,interfaces:,dependency:writer["key"],assumes:"Closed direct writer set and no reflective, mass assignment, hidden or external writes. Distinct concrete owners, standard tap and attr_reader. Unwritten and freshly loaded records may read nil. Revoke on dispatch or input set change."}}
    rows.last["origin"].delete(:interfaces) if ENV["DIRECT_OWNER_ONLY"]
  end
  File.write(out+".json",JSON.generate(d))
end
