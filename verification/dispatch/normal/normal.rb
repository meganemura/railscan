require_relative "../../../tmp/two/result_graph"
require "prism"
require "digest"

module Normal
  module_function

  # Entire definition, including parameters. No surrounding logic, blocks,
  # computed selector, splat, arbitrary argument evaluation or rescue.
  def shape(node, key)
    return unless node.is_a?(Prism::DefNode) && node.receiver.is_a?(Prism::SelfNode)
    arg = node.parameters&.requireds&.first&.slice
    return unless arg&.match?(/\A[a-z_]\w*\z/) && key.match?(/\A[a-z_]\w*\z/)
    return unless node.name.to_s.match?(/\A[a-z_]\w*!?\z/)
    %w[find_by! find_by].find do |api|
      node.slice == "def self.#{node.name}(#{arg})\n  public_send(:#{api}, #{key}: #{arg})\nend"
    end
  end

  def dependencies(api)
    raise unless %w[find_by! find_by].include?(api)
    %w[wrapper receiver kernel_dispatch lexical_scope relation_scope hit reentry] +
      [api == "find_by!" ? "raise_on_miss" : "nil_on_miss"]
  end

  def solve(owner,api,evidence)
    gaps = dependencies(api).reject { |p| evidence[p] == true }
    values = [owner]
    values << "nil" if api == "find_by"
    eq = Inference::Equation
    graph = {call:eq.new(values,[],gaps),body:eq.new([],[:call],[])}
    answer = Inference::ResultGraph.new(graph).solve.fetch(:body)
    [answer.settled? ? answer.values.to_a.join(" | ") : nil,answer.gaps.to_a]
  end
end
