# frozen_string_literal: true

require_relative "projection_calls"
require_relative "incremental_graph"

module Inference
  class ProjectionNetwork
    Context = Data.define(:id, :caller, :call, :witnesses, :evidence, :required, :inputs)
    Frame = Data.define(:id)

    def initialize(contexts, stable_frames: [])
      @rows = {}
      contexts.each do |context|
        id = context.id
        raise ArgumentError, "duplicate context" if @rows.key?([:result, id])
        frames = [context.caller, *context.witnesses.map(&:first)].uniq
        decision = ProjectionCalls.solve(context.caller, context.call, context.witnesses,
                                         context.evidence, context.required, context.inputs,
                                         stable_frames: frames)
        # The static part is checked independently of the revocable
        # premises. Only the combined answer is available to a consumer.
        deps = frames.map { Frame.new(_1) }
        deps.each { |key| @rows[key] ||= premise(key.id, stable_frames.include?(key.id)) }
        @rows[[:result, id]] = Equation.new(decision.checked.values, deps, decision.checked.gaps)
      end
      @graph = IncrementalGraph.new(@rows)
      @rows = @graph.equations.dup
      @ids = @rows.keys.grep(Frame).to_h { [_1, _1.id] }
    end

    def update(changes)
      edits = {}
      changes.each do |id, status|
        key = Frame.new(id)
        raise KeyError, "unknown frame" unless @rows.key?(key)
        saved = @ids.fetch(key)
        edits[Frame.new(saved)] = premise(saved, status)
      end
      touched = @graph.replace(edits)
      @rows.merge!(edits)
      touched
    end

    def verify!
      raise "stale premise" unless @graph.snapshot == ResultGraph.new(@rows).solve
      true
    end

    def result(context)
      answer = @graph.fetch([:result, context])
      values = answer.values.reject { _1.is_a?(Frame) }
      values.first if answer.gaps.empty? && values.one?
    end

    private

    def premise(id, status)
      status == true ? Equation.new([Frame.new(id)], [], []) : Equation.new([], [], [[:frame, id]])
    end
  end
end
