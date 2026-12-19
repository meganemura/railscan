# frozen_string_literal: true
require_relative "frozen_gateway"

# A separate path witness keeps the checker's upper bound on an impossible
# normal result out of the exported client declarations.
module FrozenPaths
  module_function

  def observe(source, relation)
    parsed = Prism.parse(source)
    return {} unless parsed.success? && parsed.value.statements.body.one?
    host = parsed.value.statements.body.first
    return {} unless Prism::ClassNode === host && !host.superclass && Prism::StatementsNode === host.body
    defs = host.body.body
    return {} unless defs.all? { Prism::DefNode === _1 && !_1.receiver && !_1.parameters }
    by_name = defs.to_h { [_1.name,_1] }
    return {} unless by_name.size == defs.size
    evidence = {}
    loop do
      size = evidence.size
      by_name.each do |name,fn|
        next if evidence.key?(name) || !(Prism::StatementsNode === fn.body && fn.body.body.one?)
        proof = evaluate(fn.body.body.first,relation,evidence)
        evidence[name] = proof.merge(method:name,source:Digest::SHA256.hexdigest(source)) if proof
      end
      break if size == evidence.size
    end
    evidence
  end

  def evaluate(call, r, known)
    return unless Prism::CallNode === call && !call.block && !call.safe_navigation?
    if !call.receiver && !call.arguments
      prior = known[call.name] or return
      return prior.merge(via:prior.fetch(:via) + [call.name])
    end
    if call.name == :new && call.receiver&.slice == r[:owner]
      return unless call.arguments&.arguments&.one?
      hash = call.arguments.arguments.first
      return unless Prism::KeywordHashNode === hash
      keys = {}
      hash.elements.each do |pair|
        return unless Prism::AssocNode === pair && Prism::SymbolNode === pair.key
        name = pair.key.unescaped.to_sym
        return if keys.key?(name) || !r[:params].include?(name)
        keys[name] = case pair.value
                     when Prism::NilNode, Prism::FalseNode then :absent
                     when Prism::IntegerNode, Prism::StringNode, Prism::TrueNode, Prism::SymbolNode then :present
                     else :unknown
                     end
      end
      return unless (r[:params] - r[:optional] - keys.keys).empty?
      return {kind: :record, keys:, via:[], constructor:call.location.start_offset, owner_source:r[:source]}
    end
    return if call.arguments
    param = r[:getters][call.name] or return
    receiver = evaluate(call.receiver,r,known)
    return unless receiver && receiver[:kind] == :record
    availability = r[:optional].include?(param) ? receiver[:keys].fetch(param,:absent) : :present
    receiver.merge(kind:availability, getter:r[:sites].fetch(call.name), param:)
  end
end
