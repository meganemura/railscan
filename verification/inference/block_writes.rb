# frozen_string_literal: true
require_relative "tuple_query"
require_relative "tuple_inputs"

# Evaluate literal and alias writes on both sides of a local test. Inputs
# remain unknown unless both checker reports supply the same tuple. Reject captured writes and any indirect control flow.
def block_exit(block,inputs=nil)
  return unless Prism::BlockNode === block && Prism::BlockParametersNode === block.parameters
  params = block.parameters.parameters
  return unless params && params.requireds == params.compact_child_nodes
  return unless params.requireds.all? { Prism::RequiredParameterNode === _1 }
  names = params.requireds.map(&:name)
  return unless names.uniq == names && block.parameters.locals.empty?
  steps = block.body&.body
  return unless steps && steps.length > 1
  last = steps.last
  return unless Prism::LocalVariableReadNode === last && last.depth.zero?
  writes = []
  initial = {}
  if inputs
    return unless inputs.size == names.size
    names.zip(inputs).each do |name,types|
      initial[name] = types.map do |value|
        writes << {name:,value:,origin:"tuple"}
        writes.size-1
      end
    end
  end
  versions = block_versions(steps[0...-1],names,initial,writes)
  return unless versions && (indices = versions[last.name]) && !indices.include?(nil)
  types = indices.map { writes.fetch(_1).fetch(:value) }.uniq.sort
  {writes:,indices:,types:,result:"::Array[#{types.join(' | ')}]"}
end

# A nil origin is an unknown input, distinct from a write of Ruby nil.
# Keep reaching definitions, including the untouched path of a modifier.
def block_versions(nodes,names,versions,writes)
  nodes.each do |node|
    if Prism::IfNode === node || Prism::UnlessNode === node
      test = node.predicate
      return unless Prism::LocalVariableReadNode === test && test.depth.zero? && names.include?(test.name)
      other = Prism::IfNode === node ? node.subsequent : node.else_clause
      return unless !other || Prism::ElseNode === other
      yes,no = versions.dup,versions.dup
      if (origins = versions[test.name])
        yes[test.name] = origins.reject { |i| i && %w[nil false].include?(writes[i][:value]) }
      end
      yes,no = no,yes if Prism::UnlessNode === node
      left = block_versions(node.statements&.body || [],names,yes,writes)
      right = block_versions(other&.statements&.body || [],names,no,writes)
      return unless left && right
      versions = names.to_h { |n| [n,left.fetch(n,[nil]) | right.fetch(n,[nil])] }
      next
    end
    return unless Prism::LocalVariableWriteNode === node && node.depth.zero? && names.include?(node.name)
    rhs = node.value
    if Prism::LocalVariableReadNode === rhs && rhs.depth.zero? && names.include?(rhs.name)
      versions[node.name] = versions.fetch(rhs.name,[nil])
    elsif (value = literal(rhs))
      versions[node.name] = [writes.size]
      writes << {name:node.name,value:,source:rhs.slice,offset:node.location.start_offset}
    else
      return
    end
  end
  versions
end

if $PROGRAM_NAME == __FILE__
  app,src,out = ARGV
  raise if File.exist?(out)
  reports = %w[scarp steep].map { JSON.parse(File.read("#{src}/#{_1}.json")).last }
  rows = Inventory.measure(app,"#{src}/sig")
  FileUtils.cp_r(src,out)
  changes = rows.filter_map do |r|
    next unless r[:decl]&.end_with?("-> untyped")
    expr = single(r)
    next unless expr&.name == :map && !expr.arguments && !expr.safe_navigation?
    proof = block_exit(expr.block)
    if !proof && ENV["TUPLE_INPUTS"] == "1" && (input = TupleInputs.extract(reports,r[:path],expr))
      paths = input[:rows].map { block_exit(expr.block,_1) }
      next if paths.any?(&:nil?)
      values = paths.flat_map { _1[:types] }.uniq.sort
      next if values.empty?
      proof = {input:,paths:,result:"::Array[#{values.join(' | ')}]"}
    end
    next unless proof
    site = [r[:path],{"line"=>expr.location.start_line,"column"=>expr.location.start_character_column},
            {"line"=>expr.message_loc.end_line,"column"=>expr.message_loc.end_character_column},"map"]
    next unless reports.all? do |rep|
      hits = map_hits(rep,r[:path],expr)
      rep["sources"][r[:path]] == r[:sha] && hits.size == 1 && hits.first.drop(1) == ["typed",["::Array#map"]]
    end
    path = "#{out}/sig/#{r[:file]}"
    text = File.read(path)
    raise unless text.scan(r[:decl]).one? && text.sub!(r[:decl],r[:decl].delete_suffix("untyped")+proof[:result])
    RBS::Parser.parse_signature(text)
    File.write(path,text)
    r.slice(:key,:sha,:body).merge(site:,proof:)
  end
  summary = [rows,Inventory.measure(app,"#{out}/sig")].map { Inventory.summary(_1) }
  p summary
  File.write("#{out}/writes.json",JSON.pretty_generate({verified:false,changes:,summary:,
    requires:"unchanged source and Array#map dispatch, normal block return",
    revoke:"rebuild on any source, target, or block scope change"}))
end
