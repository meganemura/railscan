# Research-only projection of direct private calls. Never modify Class#new.
require File.expand_path("verification/derive/inventory")
require "fileutils"
root,src,out = ARGV
def stable(rows)
  rows.each do |r|
    next unless r[:block] && r[:types][-2] != "untyped"
    r[:types][-2] = r[:member].overloads.first.method_type.block.location.source
  end
end
rows = Inventory.measure(root,src)
stable(rows)
raise unless rows.size == 81 && rows.sum { _1.fetch(:slots) } == 136
Dir.mkdir(out)
FileUtils.cp_r(src,"#{out}/sig")
proof = []
rows.each do |r|
  next unless r[:key].drop(1) == [:instance,:initialize] && r[:types].last == "void"
  node = r.fetch(:node)
  next unless node.body.is_a?(Prism::StatementsNode)
  steps = node.body.body.dup
  last = steps.pop
  simple = ->(x){ x.is_a?(Prism::InstanceVariableWriteNode) && x.value.is_a?(Prism::LocalVariableReadNode) }
  next unless steps.all?(&simple)
  next unless node.parameters.compact_child_nodes.all? do |p|
    %i[required_parameter_node required_keyword_parameter_node].include?(p.type) ||
      (p.respond_to?(:value) && p.value && [:string_node,:symbol_node,:false_node].include?(p.value.type))
  end
  if simple.call(last)
    arg = last.value.name
    i = node.parameters.compact_child_nodes.index { _1.name == arg }
    next unless i && Inventory.concrete?(r[:types][i])
    type = r[:types][i]
    why = ["last ivar write returns RHS",arg,node.parameters.compact_child_nodes[i].location.start_offset,type]
  else
    next unless ENV["SUPER_FACTS"]
    fact = JSON.parse(File.read(ENV.fetch("SUPER_FACTS"))).fetch(r[:key].first,nil)
    next unless fact && fact["sha"] == r[:sha] && fact["line"] == r[:site].first && fact["call"] == last.slice
    type = fact.fetch("result")
    why = ["super normal result",fact]
  end
  loc = r[:member].overloads.first.method_type.type.return_type.location
  file = "#{out}/sig/#{r[:file]}"
  text = File.read(file)
  raise unless text[loc.start_pos...loc.end_pos] == "void"
  text[loc.start_pos...loc.end_pos] = type.include?("|") ? "(#{type})" : type
  RBS::Parser.parse_signature(text)
  File.write(file,text)
  proof << {path:r[:path],sha:r[:sha],byte:node.name_loc.start_offset,key:r[:key],why:,type:,accepted:false}
end
after = Inventory.measure(root,"#{out}/sig")
stable(after)
rows.zip(after).each do |a,b|
  raise unless a[:key] == b[:key] && a[:types][0...-1] == b[:types][0...-1]
  next if a[:types].last == b[:types].last
  raise unless a[:types].last == "void" && proof.any? { _1[:key] == a[:key] && _1[:type] == b[:types].last }
end
File.write("#{out}/exits.json",JSON.pretty_generate(proof))
p [Inventory.summary(rows),Inventory.summary(after)]
