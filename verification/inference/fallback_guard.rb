# frozen_string_literal: true
require_relative "guarded_fallback"

module FallbackGuard
  module_function
  def unwrap(node)
    while Prism::ParenthesesNode === node && node.body&.body&.one?
      node = node.body.body.first
    end
    node
  end

  def negated(node)
    return unless Prism::CallNode === node && node.name == :! && !node.arguments && !node.block && !node.safe_navigation?
    unwrap(node.receiver)
  end

  def pattern(fn)
    return unless Prism::StatementsNode === fn.body && fn.body.body.size >= 2
    guard = fn.body.body.first
    return unless Prism::IfNode === guard && !guard.subsequent && guard.statements&.body&.one? &&
      Prism::ReturnNode === guard.statements.body.first
    pred = unwrap(guard.predicate)
    if Prism::OrNode === pred
      write = negated(pred.left)
      test = pred.right
      polarity = :falsey
    elsif Prism::AndNode === (both = negated(pred))
      write = unwrap(both.left)
      test = both.right
      polarity = :truthy
    else
      return
    end
    return unless Prism::InstanceVariableWriteNode === write
    call = write.value
    return unless Prism::CallNode === call && !call.receiver && !call.arguments && !call.block
    return unless Prism::CallNode === test && !test.safe_navigation? && !test.block &&
      Prism::InstanceVariableReadNode === test.receiver && test.receiver.name == write.name
    return unless test.arguments&.arguments.to_a.all? { Prism::InstanceVariableReadNode === _1 }
    {source:Digest::SHA256.hexdigest(fn.slice),method:fn.name,finder:call.name,position:call.location.start_offset,
      field:write.name,selector:test.name,send:test.location.start_offset,polarity:,
      continuation:fn.body.body[1].location.start_offset}
  end

  # These are facts at the continuation, not the type at each field
  # read. An intervening send needs its own effect evidence.
  def transfer(fn,producer,dispatch)
    site = pattern(fn) or return
    return unless producer && producer[:site][:method] == site[:finder] && dispatch[:site] == site && dispatch[:producer] == producer[:site] &&
      dispatch[:targets_complete] == true && dispatch[:ordinary_not] == true && dispatch[:dependencies]&.any?
    model = "::#{producer[:site][:model]}"
    remaining = producer[:inputs] - producer[:excluded] - ["nil"]
    incoming = remaining
    exceptional = []
    if dispatch[:array_missing] == true
      exceptional = remaining & ["::Array[#{model}]"]
      remaining -= exceptional
    end
    {site:,producer:,dispatch:,exceptional:,field_write:producer[:type],receiver:incoming,normal_receiver:remaining,
      after:dispatch[:preserves] == true ? remaining : nil,verified:false}
  end
end
