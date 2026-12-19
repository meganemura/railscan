# frozen_string_literal: true

# Compare definitions by owner, ordinal, file, gem and tree digest.
# The two inventories may come from different locks. Never interpret a
# shared body as an enumeration of its possible receivers.
require "set"
require_relative "../dependencies/method_digests"

module Inference
  module CohortOverlap
    def self.ids(cohort)
      cohort.fetch("results").filter_map do |row|
        next unless row.fetch("state") == "same_origin"

        key = [MethodDigests.gem_name(row.fetch("gem")), row.fetch("path"), row.fetch("key")].join(" ")
        [key, row.fetch("digest")]
      end.to_set
    end
  end
end

if $PROGRAM_NAME == __FILE__
  conditional = JSON.parse(File.read(ARGV.shift)).fetch("conditional").to_set
  ARGV.each do |file|
    cohort = Inference::CohortOverlap.ids(JSON.parse(File.read(file)))
    puts JSON.generate(file:, conditional: conditional.size, observed: cohort.size,
                       shared: (conditional & cohort).to_a.sort)
  end
end
