# frozen_string_literal: true
require "digest"
require_relative "selector_fragments"

# Research only. A reviewed closed input must cover every dispatch,
# including aliases, reflection, overrides and externally invoked methods.
# No exclusion is valid on source change or loss of that assumption.
class SelectorFlow
  def initialize(source)
    @digest = Digest::SHA256.hexdigest(source)
    parse = Prism.parse(source)
    raise ArgumentError unless parse.success?
    @nodes = [parse.value]
    @nodes.each { |n| @nodes.concat(n.compact_child_nodes) }
  end

  def infer(helper, index, closed_digest: nil)
    root = [helper,index]
    edges = {}
    queue = [root]
    values = Hash.new { |h,k| h[k] = [] }
    queue.each do |key|
      next if edges.key?(key)
      name,i = key
      sites = @nodes.grep(Prism::CallNode).select { _1.name == name }
      defs = @nodes.grep(Prism::DefNode).select { _1.name == name }
      params = defs.first&.parameters
      arg = params&.requireds&.at(i)
      return unless defs.one? && Prism::RequiredParameterNode === arg &&
        params.compact_child_nodes == params.requireds && sites.any?
      edges[key] = sites.map do |site|
        args = site.arguments&.arguments
        return unless args&.size == params.requireds.size &&
          args.none? { Prism::SplatNode === _1 || Prism::ForwardingArgumentsNode === _1 }
        caller = @nodes.grep(Prism::DefNode).find do |d|
          Prism::StatementsNode === d.body && d.body.body.include?(site)
        end
        return unless caller
        actual = args.fetch(i)
        proof = { line: site.location.start_line, caller: caller.name }
        if Prism::LocalVariableReadNode === actual
          # Only a direct symbol assignment in the initial straight-line
          # prefix can introduce a local. Reject any other possible write.
          var = actual.name
          return unless stable?(caller,var)
          init = caller.body.body.take_while { Prism::LocalVariableWriteNode === _1 }
          assignment = init.find { _1.name == var }
          if assignment
            proof[:assignment] = assignment.location.start_line
            actual = assignment.value
          else
            j = caller.parameters&.requireds&.index { _1.name == var }
            return unless j
            queue << (proof[:from] = [caller.name,j])
            next proof
          end
        end
        pattern = case actual
        when Prism::SymbolNode then [actual.unescaped.b]
        when Prism::InterpolatedSymbolNode then SelectorFragments.fragments(actual)
        end
        return unless pattern
        values[key] |= [pattern]
        proof.merge(pattern: pattern)
      end
    end
    loop do
      before = values.values.sum(&:size)
      edges.each { |k,rows| rows.each { |r| values[k] |= values[r[:from]] if r[:from] } }
      break if before == values.values.sum(&:size)
    end
    return if edges.keys.any? { values[_1].empty? }
    { source: @digest, inputs: edges, patterns: values[root],
      closed: closed_digest == @digest, status: :conditional }
  end

  def self.possible?(proof,name)
    !proof || !proof[:closed] || proof[:patterns].any? { SelectorFragments.possible?(_1,name) }
  end

  private

  def stable?(caller,var)
    nodes = [caller.body]
    nodes.each { |n| nodes.concat(n.compact_child_nodes) }
    writes = nodes.select do |n|
      n.type.to_s.start_with?("local_variable_") && n.name == var &&
        !n.is_a?(Prism::LocalVariableReadNode)
    end
    writes.empty? || (writes.one? && Prism::LocalVariableWriteNode === writes.first &&
      caller.body.body.include?(writes.first))
  end
end
