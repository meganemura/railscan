# frozen_string_literal: true

require_relative "alias_frames"

module Inference
  # All accepted sends are on implicit self. Keep one lookup world
  # throughout a chain, and quantify over worlds only at the entry.
  # The required receiver domain is an independent proof obligation.
  class AliasFamily
    Domain = Data.define(:required, :complete, :stable, :digests)
    World = Data.define(:receiver, :source, :dispatch)

    def self.covered?(domain, worlds)
      required = domain.required
      domain.complete.equal?(true) && domain.stable.equal?(true) &&
             required.is_a?(Array) && !required.empty? && required.uniq == required &&
             worlds.size == required.size && worlds.map(&:receiver).to_set == required.to_set &&
             domain.digests.is_a?(Hash) && domain.digests.keys.to_set == required.to_set &&
             worlds.all? { |w| domain.digests.fetch(w.receiver) == Digest::SHA256.hexdigest(w.source) }
    end

    def self.solve(domain, worlds, name, args)
      unless covered?(domain, worlds)
        return Answer.new(Set.new, Set[:unknown_domain])
      end
      joined = Answer.new(Set.new, Set.new)
      worlds.each do |world|
        begin
          engine = AliasFrames.new(world.source, dispatch: world.dispatch)
          answer = engine.solve(name, args)
          joined.values.merge(answer.values)
          answer.gaps.each { |gap| joined.gaps << [world.receiver, gap] }
        rescue AliasFrames::Unsupported
          joined.gaps << [world.receiver, :unsupported]
        end
      end
      joined
    end
  end
end
