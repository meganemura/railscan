# frozen_string_literal: true
require "prism"
require "digest"

module TxCast
  module_function

  # Binding and method origins are observations from a separate runner.
  # They must agree with the analysis boot before promotion.
  def derive(source,observed)
    parsed = Prism.parse(source)
    return unless parsed.success? && parsed.value.statements.body.one?
    klass = parsed.value.statements.body.first
    return unless Prism::ClassNode === klass && klass.superclass&.slice == "ActiveModel::Type::String" &&
      klass.constant_path.slice == observed[:type] && klass.body&.body&.one?
    fn = klass.body.body.first
    return unless Prism::DefNode === fn && !fn.receiver && fn.name == :cast &&
      fn.parameters&.requireds&.one? && fn.parameters.compact_child_nodes == fn.parameters.requireds &&
      Prism::StatementsNode === fn.body && fn.body.body.one?
    call = fn.body.body.first
    return unless Prism::CallNode === call && call.safe_navigation? && !call.arguments && !call.block &&
      [:upcase,:downcase,:strip,:capitalize].include?(call.name) &&
      Prism::ForwardingSuperNode === call.receiver && !call.receiver.block
    base = "ActiveModel::Type::Value"
    return unless observed[:owners] == [base,observed[:type],base,"ActiveModel::Type::String"] &&
      observed[:column] == "string" && observed[:line] == fn.location.start_line &&
      observed[:sha] == Digest::SHA256.hexdigest(source)
    {type:"::String?",operation:call.name,cast:observed,
      assumes:"matching boots, ordinary string or nil DB input, Value#deserialize and #cast, String#cast_value, core String transforms, no overrides"}
  end
end
