# frozen_string_literal: true

require "json"
require_relative "projection_network"

module Inference
  module ForwardAudit
    module_function

    # Stress the dispatch obligations against a finite cohort. The
    # complete/stable cases below are counterfactual controls only.
    def compare(audit, contexts: nil)
      observed = audit.fetch("snapshots").fetch("after")
      groups = audit.fetch("writers").select do |id, item|
        observed.dig(id, 0) == "observed" && item.dig("projection", 0) == "argument"
      end.group_by { |id, _| id.split("#").last }
      audit.fetch("forwards").filter_map do |id, row|
        call = row.fetch("forward").transform_keys(&:to_sym)
        group = groups[call[:name]]
        next unless group && group.size >= 2 && row["digest"]
        witnesses = group.map { |_, v| [[v.fetch("key"), v.fetch("digest")], v.fetch("projection").last] }
        domain = witnesses.map(&:first)
        if contexts
          control = DispatchGraph::Evidence.new(domain, true, true)
          contexts << ProjectionNetwork::Context.new(id, row.values_at("key", "digest"), call, witnesses,
                                                     control, domain, ["::String"])
        end
        solve = lambda do |rows, required, closed, input, stable = true|
          evidence = DispatchGraph::Evidence.new(rows.map(&:first), closed, closed)
          caller_id = row.values_at("key", "digest")
          frames = stable ? [caller_id, *domain] : []
          ProjectionCalls.solve(caller_id, call, rows, evidence, required, [input], stable_frames: frames)
        end
        conflict = witnesses.drop(1) + [[witnesses.first.first, 0]]
        { id:, domain:, observed: solve.call(witnesses, nil, false, "::String", false).result,
          unstable_frame: solve.call(witnesses, domain, true, "::String", false).result,
          control: solve.call(witnesses, domain, true, "::String").result,
          omitted: solve.call(witnesses.drop(1), domain, true, "::String").result,
          disagree: solve.call(conflict, domain, true, "::String").result,
          external: solve.call(witnesses, domain, true, "untyped").result }
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  puts JSON.pretty_generate(Inference::ForwardAudit.compare(JSON.parse(File.read(ARGV.fetch(0)))))
end
