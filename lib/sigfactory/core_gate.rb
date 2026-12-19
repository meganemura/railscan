# frozen_string_literal: true
# rbs_inline: enabled

require "json"
require "open3"
require "tempfile"

module Sigfactory
  # Shared helper for external proved Lean checker gates (`CoreIvar`,
  # `CoreResults`).
  #
  # Responsibility: serialize checked Ruby files and a rule name to a temporary
  # JSON file, invoke the executable named by `SIGFACTORY_CORE_CHECKER`, parse
  # its per-item verdicts, and apply the drop-only comparison between a type
  # produced by `rounds` and the type accepted by Lean.
  #
  # Boundary: does not depend on Lean at gem runtime and never ships Lean.
  module CoreGate
    TYPE_MAP = {
      "int" => "::Integer",
      "str" => "::String",
      "nil" => "nil",
      "bool" => "bool",
      "sym" => "::Symbol",
      "float" => "::Float",
      "array" => "::Array[untyped]",
      "hash" => "::Hash[untyped, untyped]",
      "range" => "::Range[untyped]",
      "regexp" => "::Regexp"
    }.freeze #: Hash[String, String]

    # @rbs checker: String?
    #: (String?) -> bool
    def self.available?(checker)
      !checker.nil? && !checker.empty? && File.file?(checker)
    end

    # Drop-only comparison shared by every Core Ruby gate: returns nil when the
    # rounds type should be kept, or a refusal reason String when it must be
    # withdrawn to untyped.
    #
    # @rbs product: String
    # @rbs types: Array[String]?
    # @rbs prefix: String
    #: (String, Array[String]?, prefix: String) -> String?
    def self.withdrawal_reason(product, types, prefix:)
      return "#{prefix}: refused by Lean checker" if types.nil? || types.empty?

      rbs = map_types(types)
      return "#{prefix}: unmapped type from Lean checker" if rbs.nil?
      return nil if members(rbs) == members(product)

      "#{prefix}: Lean type #{rbs} differs from rounds #{product}"
    end

    # The members of a union written at the top level, so the order the
    # checker and the rounds print them in does not count.
    #
    # @rbs type: String
    #: (String) -> Array[String]
    def self.members(type)
      parts = [] #: Array[String]
      depth = 0
      start = 0
      type.each_char.with_index do |char, index|
        case char
        when "[", "(" then depth += 1
        when "]", ")" then depth -= 1
        when "|"
          if depth.zero?
            parts << type[start...index].to_s.strip
            start = index + 1
          end
        end
      end
      parts << type[start..].to_s.strip
      parts.uniq.sort
    end

    # @rbs types: Array[String]
    #: (Array[String]) -> String?
    def self.map_types(types)
      mapped = types.map { TYPE_MAP[_1] }
      return nil if mapped.any?(&:nil?)

      mapped.compact.uniq.join(" | ")
    end

    # @rbs checker: String
    # @rbs texts: Hash[String, String]
    # @rbs rule: String
    # @rbs item_key: String
    #: (String, Hash[String, String], rule: String, item_key: String) -> Hash[[String, String], Array[String]?]?
    def self.run_checker(checker, texts, rule:, item_key:)
      Tempfile.create(["sigfactory-core-#{rule}", ".json"]) do |file|
        file.write(JSON.generate({ "rule" => rule, "files" => texts }))
        file.flush
        stdout, _stderr, status = Open3.capture3(checker, file.path)
        return nil unless status.success?

        parsed = JSON.parse(stdout)
        rows = parsed["results"]
        return nil unless rows.is_a?(Array)

        out = {} #: Hash[[String, String], Array[String]?]
        rows.each do |row|
          next unless row.is_a?(Hash)

          klass = row["klass"]
          item = row[item_key]
          types = row["types"]
          next unless klass.is_a?(String) && item.is_a?(String)

          out[[klass.delete_prefix("::"), item]] = types.is_a?(Array) ? types.map(&:to_s) : nil
        end
        out
      end
    rescue JSON::ParserError, SystemCallError
      nil
    end
  end
end
