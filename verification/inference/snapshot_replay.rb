# frozen_string_literal: true

require_relative "incremental_graph"

module Inference
  module SnapshotReplay
    module_function

    # A witness describes an observation, never a dispatch guarantee.
    def rows(snapshot)
      snapshot.each_with_object({}) do |(id, (state, facts)), table|
        witness = [id, state, facts]
        table[[:body, id]] = if state == "observed"
                               Equation.new([witness], [], [])
                             else
                               Equation.new([], [], [witness])
                             end
        table[[:request, id]] = Equation.new([], [[:body, id]], [])
      end
    end

    def check(before, after, reread)
      graph = IncrementalGraph.new(rows(before))
      touched = graph.reconcile(rows(after))
      expected = ResultGraph.new(rows(reread)).solve
      raise "different definitions or evidence" unless graph.snapshot == expected
      old, current = [before, reread].map { |s| s.select { |_, row| row.first == "observed" }.keys }
      { removed: old - current, added: current - old, touched:, compared: expected.size }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  require_relative "shop_strings"
  snapshots = Inference::ShopStrings.compare(*ARGV, evidence: true)
  puts JSON.pretty_generate(Inference::SnapshotReplay.check(*snapshots.values_at("before", "after", "reread")))
end
