# frozen_string_literal: true
require_relative "option_phase"
require_relative "format_proof"

module OptionLookup
  module_function

  # Record context-specific method targets without rewriting a source
  # expression or deleting a no_method diagnostic from the original report.
  def prove(source,boot,edge,builder)
    phase = OptionPhase.derive(source,boot,edge,inspect_field:edge[:inspect_field]) or return
    return unless edge[:literal_unchanged] && phase[:exact] && edge[:lookup_id] == "Hash#[]"
    body = Prism.parse(source).value.statements.body.first.body.body
    init = body.grep(Prism::DefNode).find { !_1.receiver && _1.name == :initialize }
    write = init.body.body.find { Prism::InstanceVariableWriteNode === _1 && _1.name == phase[:match][:field] }
    branch = write.value
    guard = branch.predicate
    call = branch.statements.body.first
    return if call.safe_navigation? || guard.safe_navigation?
    input = phase[:exact][:value]
    base = {phase:,first:guard.arguments.arguments.first.location.start_offset,
      second:call.receiver.location.start_offset,line:call.location.start_line,
      call:[call.location.start_offset,call.location.end_offset],status: :conditional}
    return base.merge(reached:false) unless guard.receiver.elements.map(&:unescaped).include?(input)
    decls = FormatProof.read(builder,"::String",:to_sym)
    return unless decls.one? && decls.first.values_at(:declared,:signature) == ["::String","() -> ::Symbol"]
    base.merge(reached:true,target:"::String#to_sym",receiver:"::String",decls:,
      normal:":#{input}",premises:"core literal Hash and String, identical key and stable reads, standard equality and conversion")
  rescue KeyError, RBS::BaseError
    nil
  end

  # An unobserved or omitted entry is a blocker. Never treat a skipped
  # call as a resolved call solely because its path is infeasible.
  def aggregate(rows,entries,closed:)
    return unless closed && !entries.empty? && entries.uniq == entries && rows.keys.sort == entries.sort
    proofs = rows.values
    return unless proofs.all? && proofs.map { |p| [p[:call],p[:phase][:edge].values_at(:sha,:boot)] }.uniq.one?
    reached = proofs.select { _1[:reached] }
    return unless reached.any? && reached.map { _1[:target] }.uniq.one?
    {target:reached.first[:target],inputs:rows,entries:,closed:,status: :conditional}
  end
end
