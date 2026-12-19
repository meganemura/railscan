# frozen_string_literal: true
require_relative "format_exits"
require_relative "tail_composition"

module ActionResults
  module_function

  def format(row,render)
    return unless render && render[:member]["name"] == "render"
    arms = FormatExits.exits(row[:fn]) or return
    call = row[:fn].body.body.last
    declarations = {}
    call.block.body.body.each do |send|
      leaf = send.block.body.body.last
      return unless ControllerOrigins.compatible?(leaf)
      declarations[send.name] = {site:arms.fetch(send.name),complete:true,returns:render[:types],
        origin:NormalTailGraph.site(row,leaf)}
    end
    type = FormatExits.result(arms,declarations) or return
    row.except(:fn).merge(types:[type],render:,declarations:,verified:false,
      assumes:["exact controller dispatch","standard MIME collector calls a registered handler on normal return",
        "all formats registered and distinct",*render[:assumed]])
  end

  def assignment(row)
    return if row[:key].last == :initialize # RBS uses void regardless of expression
    fn = row[:fn]
    return unless Prism::StatementsNode === fn.body
    node = fn.body.body.last
    return unless Prism::InstanceVariableWriteNode === node || Prism::LocalVariableWriteNode === node
    return if fn.breadth_first_search { |n| Prism::ReturnNode === n }
    type = TailOrigins.value(node.value) or return
    row.except(:fn).merge(types:[type],write:[node.type,node.name,node.location.start_offset],
      value:node.value.location.start_offset,verified:false)
  end

  def extend_results(rows,models,contracts,formats:true,writes:true)
    _,_,before = TailComposition.solve(rows,models,contracts,incidental:true)
    render = ControllerOrigins.contracts(contracts)[:render]
    seeds = {}
    rows.except(*before.keys).each do |key,row|
      proof = format(row,render) if formats && row[:path].include?("/app/controllers/")
      proof ||= assignment(row) if writes
      seeds[key] = proof if proof
    end
    _,links = MemoTailDispatch.build(rows,models:,closed:rows.keys.map(&:first).uniq,boot:"source hypothesis")
    [before,seeds,NormalTailGraph.solve(rows,links,seeds:before.merge(seeds))]
  end
end
