# frozen_string_literal: true
require "prism"
require "digest"
require "rbs"

module SetterTail
  module_function

  # The method's normal result is the RHS. An assignment at its caller
  # still evaluates to that caller's own argument.
  def derive(fn,owner,sites,returns)
    return unless !fn.receiver && Prism::StatementsNode === fn.body
    return if fn.body.breadth_first_search { |n| %i[return_node block_node lambda_node begin_node def_node yield_node].include?(n.type) }
    write = fn.body.body.last
    return unless Prism::CallNode === write && write.attribute_write? && !write.safe_navigation?
    return unless Prism::SelfNode === write.receiver && write.arguments&.arguments&.one?
    rhs = write.arguments.arguments.first
    return unless Prism::CallNode === rhs && !rhs.receiver && !rhs.arguments && !rhs.block
    key = [owner,rhs.name]
    site = rhs.location.start_offset
    return unless sites[site] == [key]
    seed = returns[key]
    return unless seed && seed[:origin] && seed[:type] && !seed[:type].match?(/\b(untyped|top|void|bot)\b/)
    type = RBS::Parser.parse_type(seed[:type])
    return unless RBS::Types::ClassInstance === type && type.args.empty? && type.name.to_s.start_with?("::")
    {key:[owner,fn.name],type:type.to_s,site:,dependency:key,seed:,sha:Digest::SHA256.hexdigest(fn.slice),
      requires:"unique reader dispatch, ordinary assignment, normal exit only",verified:false}
  end
end
