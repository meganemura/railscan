# frozen_string_literal: true

# Resolve normal exits under a proposed dispatch relation, then audit
# every reachable obligation independently. A solved SCC is not itself
# evidence that all receivers or replacement definitions were covered.
require_relative "result_graph"

module Inference
  class DispatchGraph
    VALUES = %w[true false nil self ::String ::Integer ::Float ::Symbol].freeze
    Site = Data.define(:offset, :name, :on_self)
    Body = Data.define(:key, :digest, :terms)
    Evidence = Data.define(:targets, :complete, :stable)
    Decision = Data.define(:proposal, :checked) do
      # Agreement across all exits is required for a single result.
      # The surrounding pipeline still owns source and checker validation.
      def result
        checked.values.first if checked.settled? && checked.values.one?
      end
    end

    def initialize(bodies)
      @bodies = bodies.group_by { [_1.key, _1.digest] }
    end

    def equations(evidence, required: {})
      proposed = {}
      audited = {}
      @bodies.each do |id, definitions|
        values = []
        dependencies = []
        invalid = []
        obligations = []
        if definitions.one? && id.last.is_a?(String) && !id.last.empty? && !definitions.first.terms.empty?
          definitions.first.terms.each do |term|
            if term.is_a?(String)
              VALUES.include?(term) ? values << term : invalid << [:unsupported_value, id]
              next
            end
            site = [*id, term]
            fact = evidence.fetch(site, nil)
            if !term.is_a?(Site) || term.on_self != true
              invalid << [:receiver, site]
              next
            end
            unless fact.is_a?(Evidence) && fact.targets.is_a?(Array) && !fact.targets.empty?
              invalid << [:no_targets, site]
              next
            end

            # Alias resolution needs its own proof. A body for a different
            # method cannot stand in for this site by result equality.
            unless fact.targets.all? { |key, _| key.is_a?(String) && key.sub(/@\d+\z/, "").end_with?("##{term.name}", ".#{term.name}") }
              invalid << [:wrong_name, site]
              next
            end
            dependencies.concat(fact.targets)
            obligations << [:incomplete, site] unless fact.complete == true
            obligations << [:unstable, site] unless fact.stable == true
            expected = required.fetch(site, nil)
            if !expected.is_a?(Array) || expected.empty?
              obligations << [:unknown_domain, site]
            else
              (expected - fact.targets).each { |target| obligations << [:missing_witness, site, target] }
              (fact.targets - expected).each { |target| obligations << [:unexpected, site, target] }
              if expected.uniq.size != expected.size || fact.targets.uniq.size != fact.targets.size
                obligations << [:duplicate, site]
              end
            end
          end
        else
          invalid << [:unbound, id]
        end
        proposed[id] = Equation.new(values, dependencies, invalid)
        audited[id] = Equation.new(values, dependencies, invalid + obligations)
      end
      [proposed, audited]
    end

    def solve(evidence, required: {})
      proposed, audited = equations(evidence, required: required)
      solutions = ResultGraph.new(proposed).solve
      checks = ResultGraph.new(audited).solve
      solutions.to_h { |id, answer| [id, Decision.new(answer, checks.fetch(id))] }
    end
  end
end
