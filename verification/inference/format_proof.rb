# frozen_string_literal: true
require "rbs"
require_relative "format_exits"

# The caller supplies the complete receiver set for a pinned boot. Inspect
# every overload, including inherited ones, without trusting the selected arm.
module FormatProof
  module_function

  def read(builder, owner, name)
    type = RBS::TypeName.parse(owner)
    raise ArgumentError unless type.absolute?
    method = builder.build_instance(type).methods.fetch(name)
    method.defs.map do |d|
      loc = d.member.location
      {owner:owner, declared:d.defined_in.to_s, name:name, signature:d.type.to_s,
       source:Digest::SHA256.hexdigest(loc.buffer.content),line:loc.start_line,
       result:d.type.type.return_type.to_s}
    end
  end

  def check(builder, owners, arms)
    return {status: :unsupported} unless arms&.any? && owners.any?
    rows = owners.uniq.map { read(builder,_1,:render) }
    return {status: :unread} if rows.any?(&:empty?)
    returns = rows.flatten.map { _1[:result] }
    proof = arms.transform_values { |site| {site:,complete:true,returns:} }
    result = FormatExits.result(arms,proof)
    {status:result ? :conditional : :hold, result:, rows:, proof:,
     assumes:"all runtime receivers covered, standard collector selects a registered handler, no replacement of render or respond_to"}
  rescue StandardError => e
    {status: :unread, reason:e.class.name}
  end
end
