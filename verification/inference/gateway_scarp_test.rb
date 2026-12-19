# frozen_string_literal: true
# Replay the same syntax against absent, duplicate and incompatible calls.
require "test_helper"
require_relative "gateway_scarp"
klass = Class.new(Sigfactory::ScarpProject) { prepend GatewayScarp }
project = klass.allocate
dir,trace = ARGV
path = File.join(dir,"app/models/order.rb")
ast = Steep::Source.new_parser.parse(Parser::Source::Buffer.new(path,1,source:File.read(path)))
queue = [ast]
queue.each { |n| queue.concat(n.children.grep(Parser::AST::Node)) }
defs = queue.select { _1.type == :def && _1.children.first.to_s.start_with?("report_") }
raise unless defs.size == 4
table = GatewayBoot.table(Sigfactory::Facts.load(File.join(dir,".sigfactory/facts.json")),Shop.declarations)
rows = JSON.parse(File.readlines(trace).last).fetch("calls")
prove = lambda do |entries, declarations = table|
  index = entries.group_by { [project.send(:range_in,_1), _1["method_name"]] }
  defs.filter_map do |n|
    proof = project.scarp_proof(n.children.last,index,declarations,"::Order")
    n.children.first if proof
  end.sort
end
expected = %i[report_optional report_total]
raise unless prove.call(rows) == expected
%w[add errors].each do |name|
  edge = rows.find { _1["method_name"] == name }
  absent = rows.reject { _1.equal?(edge) }
  raise unless prove.call(absent).size == 1 && prove.call(rows+[edge]).size == 1
  {"method_decls"=>[], "receiver_type"=>"untyped","kind"=>"untyped","return_type"=>"untyped",
   "keyword_splats"=>["untyped"],"method_name"=>"other"}.each do |key,value|
    raise key unless prove.call(absent+[edge.merge(key=>value)]).size == 1
  end
  raise unless prove.call(rows,table.reject { |(_,method),_| method.to_s == name }).empty?
end
puts "two direct witnesses; losses confined to dependent exits"
