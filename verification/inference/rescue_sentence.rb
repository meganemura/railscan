# frozen_string_literal: true
require "prism"
require "digest"

module RescueSentence
  module_function
  def contracts(paths)
    hashes = paths.map { Digest::SHA256.file(_1).hexdigest }
    raise unless hashes == %w[29dc278ef46777c69979ae037947acc7895dbb5c64234dc6cf024777b06b7dec c7c2efda79642d9b648831d8949e8a3ec6208aea9478ee4330690ab649b592d4 a573bff800836328a7c1a82fe0aac7cd5e9c83a857bb710566f40ff5763892e6]
    hashes
  end

  def derive(call,tree)
    args = call.arguments&.arguments
    return unless !call.block && args&.one?
    n = args.first
    %i[to_sentence full_messages errors record].each do |name|
      return unless Prism::CallNode === n && n.name==name && !n.arguments && !n.block && !n.safe_navigation?
      n = n.receiver
    end
    return unless Prism::LocalVariableReadNode === n && n.depth.zero?
    res = tree.breadth_first_search do |r|
      Prism::RescueNode === r && r.exceptions.map(&:slice)==["ActiveRecord::RecordInvalid"] &&
        Prism::LocalVariableTargetNode === r.reference && r.reference.name==n.name &&
        r.statements&.breadth_first_search { _1.equal?(call) }
    end
    return unless res
    return if tree.breadth_first_search { |x| x!=res.reference && x.respond_to?(:name) && x.name==n.name &&
      !x.is_a?(Prism::LocalVariableReadNode) && x.type.to_s.start_with?("local_variable") }
    {line:res.location.start_line,offset:args.first.location.start_offset,
      rule:"RecordInvalid#record may be nil. Only normal non-safe chained exit under standard AR record, ActiveModel::Errors#full_messages returns Array, ActiveSupport Array#to_sentence returns String. No custom record/errors, binding mutations or overrides."}
  end
end
