# frozen_string_literal: true
require_relative "transaction_flow"
src = <<~CODE
  module M
    def outer
      update if ready
    end
    def update
      transaction do
        x = change
        insert unless x
      end
    end
    def insert
      change
    end
    def cycle
      cycle
    end
  end
CODE
nodes = [Prism.parse(src).value]
nodes.each { nodes.concat(_1.compact_child_nodes) }
pairs = nodes.grep(Prism::CallNode).map do |n|
  decl = n.name == :transaction ? "::ActiveRecord::Transactions#transaction" : "::M##{n.name}"
  type = {change:"(::Integer | nil)",ready:"(::String | nil)"}.fetch(n.name,"untyped")
  row = {"kind"=>"typed","method_decls"=>[decl],"return_type"=>type}
  [[n.location.start_offset,n.location.end_offset,n.name.to_s],row,row.dup]
end
seeds = {"change"=>"::Integer?","ready"=>"::String?"}
check = ->(p) { TransactionFlow.solve(src,p,seeds)&.last }
raise unless check.call(pairs).transform_values { _1[:round] } == {"insert"=>1,"update"=>2,"outer"=>3}
raise if check.call(pairs+pairs)
raise unless check.call(pairs.reject { _1.first.last=="change" }).empty?
raise unless check.call(pairs.reject { _1.first.last=="ready" }).keys == %w[insert update]
pairs.find { _1.first.last=="transaction" }.last["method_decls"] = ["::Other#transaction"]
raise unless check.call(pairs).keys == ["insert"]
def outer_call(arg)
  tree = Prism.parse("def f; change(#{arg}); end")
  raise unless tree.success?
  tree.value.statements.body.first.body.body.first
end
raise unless TransactionFlow.plain_arguments?(outer_call('"q", id, clean(text)'))
raise if TransactionFlow.plain_arguments?(outer_call('map { return "other" }'))
raise if TransactionFlow.plain_arguments?(outer_call('clean(map { return "other" })'))
raise if TransactionFlow.plain_arguments?(outer_call('clean(&callback)'))
