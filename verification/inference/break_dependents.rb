# frozen_string_literal: true
require_relative "break_transfer"

module BreakDependents
  module_function
  def solve(source)
    known = BreakTransfer.solve(source)
    return {} if known.empty?
    owner = Prism.parse(source).value.statements.body.first
    extra = {}
    owner.body.body.each do |fn|
      next unless Prism::StatementsNode === fn.body && !known.key?(fn.name)
      stmts = fn.body.body
      node = stmts.last
      if stmts.size == 3
        first,last,read = stmts
        next unless Prism::LocalVariableWriteNode === first && Prism::LocalVariableWriteNode === last &&
          Prism::LocalVariableReadNode === read && first.name == last.name && last.name == read.name
        fact = BreakTransfer.exit_fact(first.value,fn) or next
        result = BreakTransfer.literal(last.value) or next
        rule = :overwrite
      elsif stmts.one? && Prism::CallNode === node && node.name == :size && !node.arguments && !node.block
        recv = node.receiver
        next unless Prism::CallNode === recv && !recv.receiver && !recv.arguments && !recv.block
        fact = known[recv.name] or next
        next unless fact[:types] == ["::String"]
        result = "::Integer"
        rule = :standard_string_size
      elsif stmts.one? && Prism::CallNode === node && node.name == :each && !node.arguments &&
          Prism::ArrayNode === node.receiver && Prism::BlockNode === node.block && !node.block.parameters &&
          Prism::StatementsNode === node.block.body && node.block.body.body.one?
        fact = BreakTransfer.exit_fact(node.block.body.body.first,fn) or next
        result = BreakTransfer.literal(node.receiver) or next
        rule = :standard_outer_each
      else
        next
      end
      extra[fn.name] = {verified:false,rule:,result:,dependency:fact,offset:node.location.start_offset,
        source:Digest::SHA256.hexdigest(source),requires:"closed direct dispatch and standard core methods"}
    end
    extra
  end
end
