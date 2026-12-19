# frozen_string_literal: true
require_relative "inventory"
require "fileutils"
require "open3"
require "tempfile"

# Structural gate from 1522 tuple_flow.rb. No dispatch inferred from syntax.
def projection(expr)
  return unless Prism::CallNode === expr && expr.name == :map && !expr.arguments && Prism::CallNode === expr.receiver
  block = expr.block
  return unless Prism::BlockNode === block && Prism::BlockParametersNode === block.parameters
  params = block.parameters.parameters
  return unless params && params.requireds.size >= 2 && params.requireds == params.compact_child_nodes
  return unless params.requireds.all? { Prism::RequiredParameterNode === _1 }
  names = params.requireds.map(&:name)
  return unless names.uniq == names && block.parameters.locals.empty?
  return unless Prism::StatementsNode === block.body && block.body.body.one?
  read = block.body.body.first
  return unless Prism::LocalVariableReadNode === read && read.depth.zero? && (index = names.index(read.name))
  [names.size,index]
end

root,sig,out = ARGV
rows = Inventory.measure(root,sig)
maps = []
rows.each do |r|
  node = r[:node].body
  next unless node
  node.breadth_first_search do |n|
    if Prism::CallNode === n && n.name == :map
      maps << [r[:path],r[:sha],n.location.start_line,n.slice]
    end
    false
  end
  next unless Prism::StatementsNode === node && node.body.one?
  abort "needs dispatch and producer evidence" if projection(node.body.first)
end

idx = Inventory.index(sig)
def field(idx,owner,name)
  xs = idx.fetch([owner,:instance,name])
  raise unless xs.one? && xs.first.last.overloads.one?
  type = xs.first.last.overloads.first.method_type.type.return_type.to_s
  raise unless Inventory.concrete?(type)
  type
end
note = field(idx,"::Order::_Record",:note)
id = field(idx,"::Order",:customer_id)
total = field(idx,"::Order",:total)
queries = []
[[],[:total],[:id],[:total,:id]].each do |lost|
  t = total unless lost.include?(:total)
  i = id unless lost.include?(:id)
  [[0,[[note,i]]],[1,[[t,i]]],[0,[[t,i]]],[0,[[note,i],[i,note]]]].each do |col,paths|
    expr = Prism.parse("rows.map { |a,b| #{%w[a b][col]} }").value.statements.body.first
    arity,index = projection(expr)
    raise unless [arity,index] == [2,col]
    queries << {arity:arity,index:index,rows:paths}
  end
end
[[],[[note]],[[note,id],[nil,id]]].each { queries << {arity:2,index:0,rows:_1} }
Tempfile.create do |f|
  f.write(JSON.generate(queries))
  f.flush
  stdout,status = Open3.capture2("lean","--run","#{__dir__}/Tuple.lean",f.path)
  raise stdout unless status.success?
  answers = JSON.parse(stdout.lines.last)
  raise unless answers.last(3) == [nil]*3
  raise unless answers.first(16).each_slice(4).map { _1.compact.size } == [4,3,2,1]
  raise unless answers.first(4) == [[note],[id],[total],[note,id]]
  puts JSON.pretty_generate(maps:maps,eligible:0,controls:queries,results:answers)
end
raise if File.exist?(out)
FileUtils.cp_r(sig,out)
