# frozen_string_literal: true

# The private instance methods and initializers in the generated full
# signatures. This subset never supplies an own-run or tests denominator.
require_relative "own_results"
require "digest"

module FullParameters
  def self.count(root, tests: false, baseline: nil)
    index = Hash.new { |h, k| h[k] = [] }
    files = Dir.glob("sig/sigfactory/**/*.rbs", base: root)
    return if files.empty?

    files.each do |path|
      declarations = RBS::Parser.parse_signature(File.read(File.join(root, path))).last
      OwnResults::SavedParameters.collect(declarations, "", index)
    end
    observed = {}
    reasons = {}
    digests = {}
    definitions = 0
    OwnResults::Source.new(root, include_specs: tests).defs.each do |name, definition|
      next if definition == :twice || (!tests && !definition.path.start_with?("app/", "lib/")) || !name.include?("#")

      members = index[name]
      next unless name.end_with?("#initialize") || members.any? { _1.visibility == :private }

      keys = definition.parameters.select { |kind, _| %i[required optional post keyword optional_keyword].include?(kind) }
      next if keys.empty?

      definitions += 1
      path = definition.path
      digest = digests[path] ||= Digest::SHA256.file(File.join(root, path)).hexdigest
      types = OwnResults::SavedParameters.match(members, definition.parameters)
      matched = types.is_a?(Hash) && matching_names?(members.first, definition)
      keys.each do |key|
        id = Digest::SHA256.hexdigest(JSON.generate([path, digest, name, key]))
        yield name, definition, key, types.fetch(key), id if matched && block_given?
        observed[id] = if !matched
                         :missing
                       elsif OwnResults::SavedParameters.unknown?(types.fetch(key))
                         reasons[id] = "#{path}:#{definition.line} #{name} #{key.join(' ')} → #{types.fetch(key)}"
                         :untyped
                       else
                         :typed
                       end
      end
    end
    result = { definitions:, slots: tally(observed.values) }
    return result.merge(slot_ids: observed.keys, typed_slot_ids: observed.keys.select { observed[_1] == :typed }) unless tests

    # Recount every value from the
    # tests signatures, including full slots absent from this population.
    ids = baseline && baseline["slot_ids"]
    if ids.is_a?(Array) && ids.uniq.size == ids.size && ids.size == baseline.dig("slots", "total")
      result[:same_slots] = tally(ids.map { observed.fetch(_1, :missing) })
      typed = baseline["typed_slot_ids"]
      if typed.is_a?(Array) && typed.size == baseline.dig("slots", "typed") && (typed & ids).size == typed.size
        result[:losses] = typed.filter_map { reasons[_1] }
      end
    end
    result
  end

  def self.tally(states)
    states.tally(total: states.size, typed: 0, untyped: 0, missing: 0)
  end

  def self.matching_names?(member, definition)
    fn = member.overloads.first.method_type.type
    inputs = fn.required_positionals + fn.optional_positionals + fn.trailing_positionals
    inputs.all?(&:name) && inputs.map(&:name) == definition.positional_names
  end
end
