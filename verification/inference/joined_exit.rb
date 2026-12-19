# frozen_string_literal: true
require_relative "uniform_contract"
require_relative "exit_slice"

module JoinedExit
  module_function

  def derive(builder, owners, fn)
    paths = UniformExit.paths(fn) or return
    return if paths.empty?
    parts = paths.map do |node|
      if (type = ExitSlice.literal(node))
        {result:type, line:node&.location&.start_line, literal:true}
      else
        site = UniformExit.shape(node) or return
        proof = UniformContract.derive(builder,owners,{send:node.name,sites:[site]})
        return unless proof && proof[:status] == :conditional
        proof
      end
    end
    types = parts.map { _1.fetch(:result) }.uniq.sort
    {status: :conditional, result:types.one? ? types.first : "(#{types.join(' | ')})",
     parts:, source:Digest::SHA256.hexdigest(fn.slice), premises:"normal control and complete dispatch at each send"}
  end
end
