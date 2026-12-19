# frozen_string_literal: true
require "digest"

# Research only. A wildcard minus a finite set on normal completion.
# Each certificate needs an exact site, an unchanged selector between
# validation and use, and a non-returning failure with no bypass.
module NormalSelector
  ENUM = "1e8a16d0b446ccf1519bbce3fa7561bbe4b167c093af6603dbcbfda25ad5d994"
  ATTR = "08c8fbb6b745159e7c6ca4c9441ab41a32185172ccfe5aad6bf626dc93c7ca56"
  EXCLUDED = %w[private public protected allocate new name superclass id].freeze
  ASSUMPTIONS = %w[standard_AR_conflict_dispatch stable_pluralize stable_inflections
                   immutable_inputs ordinary_String no_overrides].freeze

  def initialize(texts,hierarchy)
    super
    @negative = {}
    return unless ENV["NORMAL"] == "1"
    attr = ENV.fetch("ATTR")
    return unless Digest::SHA256.file(attr).hexdigest == ATTR
    texts.each do |path,src|
      next unless Digest::SHA256.hexdigest(src) == ENUM
      # Refuse multiple wildcard sources, even on the same source line.
      label = "define_method at #{path}:233"
      key = ["*",nil]
      next unless @names[key] == label
      @negative["*"] = [label,EXCLUDED]
      @names.delete(key)
      @patterns["*"] ||= []
    end
  end

  def matching(host,name)
    other = super
    return other if other
    label,excluded = @negative[host]
    label if label && !excluded.include?(name)
  end
end
