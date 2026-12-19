# frozen_string_literal: true

require "prism"
require "digest"
require_relative "result_graph"

module Inference
  # Conditional evidence only: the caller must supply exact dispatch
  # witnesses and distinct identities for already allocated arrays.
  # A matching source digest is necessary, never a dispatch proof.
  class AliasFrames
    Unsupported = Class.new(StandardError)
    Cell = Data.define(:id)
    Frame = Data.define(:name, :args)
    External = Data.define(:index, :truth)
    Witness = Data.define(:site, :target, :definition, :source, :complete, :stable)

    def initialize(source, dispatch:, budget: 256)
      tree = Prism.parse(source)
      raise Unsupported unless tree.success?
      @methods = {}
      tree.value.statements.body.each do |d|
        raise Unsupported unless d.is_a?(Prism::DefNode) && !d.receiver && !@methods.key?(d.name)
        @methods[d.name] = d
      end
      @dispatch = dispatch.to_h.dup.freeze
      @budget = budget
      @snapshot = Digest::SHA256.hexdigest(source)
    end

    def solve(name, args, &demand)
      raise Unsupported unless args.all? { _1.is_a?(Cell) || _1 == true || _1 == false || _1 == :external }
      unless witnessed?([:entry, name], name)
        return Answer.new(Set.new, Set[[:unverified_entry, name]])
      end
      inputs = args.each_with_index.map { |arg, i| arg == :external ? External.new(i, nil) : arg }
      entry = Frame.new(name, inputs.freeze)
      rows = {}
      queue = [entry]
      queue.each do |frame|
        next if rows.key?(frame)
        return Answer.new(Set.new, Set[:budget]) if rows.size >= @budget
        row = compile(frame, &demand)
        rows[frame] = row
        queue.concat(row.dependencies)
      end
      ResultGraph.new(rows).solve.fetch(entry)
    end

    private

    # A witness for another call to the same method cannot be reused.
    # Completeness and stability must come from the dispatch analysis.
    def witnessed?(site, name)
      definition = @methods[name]
      evidence = @dispatch.fetch(site, nil)
      definition && evidence.is_a?(Witness) && evidence.site == site &&
        evidence.source == @snapshot && evidence.target == name &&
        evidence.definition == definition.location.start_offset &&
        evidence.complete.equal?(true) && evidence.stable.equal?(true)
    end

    def compile(frame, &demand)
      d = @methods.fetch(frame.name)
      params = d.parameters
      raise Unsupported unless params && params.compact_child_nodes == params.requireds &&
                               params.requireds.all? { _1.is_a?(Prism::RequiredParameterNode) }
      names = params.requireds.map(&:name)
      raise Unsupported unless names.uniq.size == names.size && names.size == frame.args.size
      env = names.zip(frame.args).to_h
      row = Equation.new([], [], [])
      visit(d.body, env, row, frame, &demand)
      row
    rescue Unsupported, KeyError
      Equation.new([], [], [[:opaque, frame.name]])
    end

    def atom(node, env)
      case node
      when Prism::LocalVariableReadNode then env.fetch(node.name)
      when Prism::TrueNode then true
      when Prism::FalseNode then false
      else raise Unsupported
      end
    end

    def visit(node, env, row, frame, &demand)
      case node
      when Prism::StatementsNode
        raise Unsupported unless node.body.one?
        visit(node.body.first, env, row, frame, &demand)
      when Prism::ParenthesesNode
        visit(node.body, env, row, frame, &demand)
      when Prism::LocalVariableReadNode
        cell = atom(node, env)
        raise Unsupported unless cell.is_a?(Cell)
        row.values << cell
      when Prism::IfNode
        test = atom(node.predicate, env)
        if test.is_a?(External)
          # Only split a demanded predicate. All copies of this input
          # share its truth assignment, including on recursive calls.
          if test.truth.nil?
            demand&.call(test.index)
            [false, true].each do |truth|
              refined = frame.args.map { |arg| arg == test ? test.with(truth:) : arg }
              row.dependencies << Frame.new(frame.name, refined.freeze)
            end
            return
          end
          test = test.truth
        end
        if test == false
          raise Unsupported unless node.subsequent.is_a?(Prism::ElseNode)
          visit(node.subsequent.statements, env, row, frame, &demand)
        else
          visit(node.statements, env, row, frame, &demand)
        end
      when Prism::CallNode
        raise Unsupported if node.receiver || node.block || !node.arguments
        site = [frame.name, node.location.start_offset]
        unless witnessed?(site, node.name)
          row.gaps << [:unverified_call, site]
          return
        end
        actuals = node.arguments.arguments.map { atom(_1, env) }
        row.dependencies << Frame.new(node.name, actuals.freeze)
      else raise Unsupported
      end
    end
  end
end
