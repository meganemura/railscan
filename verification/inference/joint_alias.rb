# frozen_string_literal: true

require_relative "alias_family"

module Inference
  # Correlate normal results of pure selectors on the same implicit self.
  # A Gate denotes an SSA value, never a spelling that may be reassigned.
  # Inputs are pre-evaluated. No intervening effect or re-entry is allowed.
  class JointAlias
    Gate = Data.define(:id)
    Call = Data.define(:site, :name, :args)
    World = Data.define(:receiver, :source, :dispatch, :entries)
    Sequence = Data.define(:calls, :stable_inputs, :pure_interval)

    def self.solve(domain, worlds, sequence, budget: 128)
      calls = sequence.calls
      unless sequence.stable_inputs.equal?(true) && sequence.pure_interval.equal?(true) &&
             !calls.empty? && calls.map(&:site).uniq.size == calls.size &&
             calls.all? { |c| c.args.all? { |x| x.is_a?(Gate) || x.is_a?(AliasFrames::Cell) || x == true || x == false } }
        return Answer.new(Set.new, Set[:open_interval])
      end
      unless AliasFamily.covered?(domain, worlds)
        return Answer.new(Set.new, Set[:unknown_domain])
      end
      tuples = Set.new
      worlds.each do |world|
        engines = calls.map do |call|
          proof = world.entries.fetch(call.site, nil)
          unless proof.is_a?(AliasFrames::Witness) && proof.site == [:caller, call.site]
            return Answer.new(Set.new, Set[:missing_site])
          end
          entry = [:entry, call.name]
          AliasFrames.new(world.source, dispatch: world.dispatch.merge(entry => proof.with(site: entry)))
        end
        todo = [{}]
        until todo.empty?
          return Answer.new(Set.new, Set[:budget]) if (budget -= 1) < 0
          env = todo.pop
          tuple = []
          split = nil
          calls.each_with_index do |call, i|
            args = call.args.map { |x| x.is_a?(Gate) ? env.fetch(x, :external) : x }
            # The frame carries the original position through permutations
            # and recursion. Ignore inputs never tested by the selector.
            demanded = nil
            answer = engines[i].solve(call.name, args) { |index| demanded ||= call.args.fetch(index) }
            if answer.settled? && answer.values.one?
              tuple << answer.values.first
            else
              split = demanded
              return Answer.new(Set.new, Set[[:unresolved, call.site]]) unless split
              break
            end
          end
          if split
            todo << env.merge(split => true) << env.merge(split => false)
          else
            tuples << tuple.freeze
          end
        end
      end
      Answer.new(tuples, Set.new)
    rescue AliasFrames::Unsupported
      Answer.new(Set.new, Set[:unsupported])
    end
  end
end
