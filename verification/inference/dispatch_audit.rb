# frozen_string_literal: true

# Read the existing exit equation extractor as an optional experiment.
# Compare lexical guesses with the same graph without any authority to
# close dispatch. Do not emit RBS or assume a unique name proves a call.
require_relative "dispatch_graph"
require_relative "../dependencies/locked_files"

module Inference
  class DispatchAudit
    def initialize
      @bodies = []
      @by_name = Hash.new { |h, k| h[k] = [] }
    end

    def add(id, path, source)
      program = Prism.parse(source)
      return unless program.success?

      methods = MethodDigests.methods(source).to_h { [_1.range.begin, _1] }
      program.value.breadth_first_search do |node|
        next unless node.is_a?(Prism::DefNode)

        method = methods.fetch(node.location.start_offset)
        key = MethodDigests.key(id, path, method)
        @by_name[method.key.sub(/@\d+\z/, "")] << [key, method.digest]
        record = ExitEquations.extract(node, key, method.digest)
        next unless record
        terms = record.terms.map do |term|
          term.is_a?(String) ? term : DispatchGraph::Site.new(term.offset, term.name, term.on_self)
        end
        @bodies << DispatchGraph::Body.new(key, method.digest, terms)
        false
      end
    end

    def lexical_edges
      facts = {}
      @bodies.each do |body|
        owner = body.key.split.last.sub(/([#.])[^#.]+@\d+\z/, '\1')
        body.terms.grep(DispatchGraph::Site).each do |term|
          targets = @by_name["#{owner}#{term.name}"]
          next unless term.on_self && targets.one?

          facts[[body.key, body.digest, term]] = DispatchGraph::Evidence.new(targets, false, false)
        end
      end
      facts
    end

    def equations = DispatchGraph.new(@bodies).equations(lexical_edges).last

    def report
      facts = lexical_edges
      decisions = DispatchGraph.new(@bodies).solve(facts)
      dependent = @bodies.select { _1.terms.any?(DispatchGraph::Site) }
      impact = Hash.new { |h, k| h[k] = Set.new }
      gains = []
      adopted = []
      dependent.each do |body|
        id = [body.key, body.digest]
        decision = decisions.fetch(id)
        adopted << id if decision.result
        next unless decision.proposal.settled? && decision.proposal.values.one?

        gains << id
        decision.checked.gaps.each do |reason, site|
          impact[site] << id if reason == :unknown_domain
        end
      end
      { bodies: @bodies.size, dependent: dependent.size, guessed_sites: facts.size,
        conditional: gains.sort, accepted: adopted.sort,
        roots: impact.map { |site, ids| [site.first, site.last.offset, site.last.name, ids.size] }
                     .sort_by { |key, offset, _, size| [-size, key, offset] } }
    end

    def self.scan(cache, lock, extractor)
      require File.expand_path(extractor)
      audit = new
      Inventory.packages(File.read(lock), cache).each do |package|
        abort "unverified archive" unless package[:sha256]
        id = package.fetch(:id)
        Inventory.ruby_texts(File.join(cache, "#{id}.gem")).each do |path, source|
          audit.add(id, path, source) if path.start_with?("lib/")
        end
      end
      audit
    end
  end
end

puts JSON.pretty_generate(Inference::DispatchAudit.scan(*ARGV).report) if $PROGRAM_NAME == __FILE__
