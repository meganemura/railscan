# frozen_string_literal: true
require_relative "job_outcomes"
require_relative "result_graph"

# Keep a dependency symbolic even after the checker sees our last RBS.
# It must never become its own seed when the concrete exit disappears.
class JobRecursiveExits < JobOutcomes
  def initialize(row,positions,names)
    super(row,positions)
    @names = names
  end

  def truth(v)
    return [true,false] if Symbol === v.type
    super
  end

  def visit(node)
    if Prism::CallNode === node && !node.receiver && @names.include?(node.name)
      inspect_nested(node)
      return value(node,node.name,["private/#{node.name}/#{node.location.start_offset}"])
    end
    if ENV["JOB_EMPTY"] == "1" && Prism::CallNode === node && node.name == :empty? &&
       node.receiver && !node.arguments && !node.block && !node.safe_navigation?
      loc = node.location
      hits = @positions.select do |(path,a,b,name),kind,decl,type|
        path == @row[:path] && name == "empty?" && kind == "typed" && type == "untyped" &&
          decl == ["::ActiveRecord::Associations::CollectionProxy#empty?"] &&
          a.values_at("line","column") == [loc.start_line,loc.start_character_column] &&
          b.values_at("line","column") == [loc.end_line,loc.end_character_column]
      end
      if hits.one?
        inspect_nested(node)
        return %w[true false].flat_map { |t| value(node,t,["Rails CollectionProxy#empty?() -> bool",hits.first.to_json]) }
      end
    end
    super
  end

  def self.solve(local,positions,names)
    traces = {}
    equations = {}
    local.each do |r|
      name = r[:key].last
      next unless names.include?(name)
      trace = catch(:gap) { new(r,positions,names).visit(r[:node].body) }
      traces[name] = Array === trace ? trace.map(&:to_h) : trace
      values = Array === trace ? trace.reject { _1.kind == :raise }.map(&:type) : [nil]
      deps,terms = values.partition { Symbol === _1 }
      gaps = terms.include?(nil) || values.empty? ? [name] : []
      equations[name] = Inference::Equation.new(terms.compact,deps,gaps)
    end
    answers = Inference::ResultGraph.new(equations).solve
    types = answers.filter_map do |name,a|
      next unless a.settled?
      [name,a.values.to_a.sort.join(" | ")]
    end.to_h
    [types,traces]
  end
end
