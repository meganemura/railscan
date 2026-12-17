# frozen_string_literal: true

# Measure parameter changes on a disposable copy of the off signatures.
# Keep the ordinary comparison even when this control cannot be checked.
require "tmpdir"

module OwnResults
  module ParameterControl
    module_function

    def positions(root, source, gains)
      index = Hash.new { |h, k| h[k] = [] }
      files = {}
      Dir.glob("sig/{sigfactory,own_results}/**/*.rbs", base: root).each do |path|
        buffer = RBS::Buffer.new(name: path, content: File.read(File.join(root, path)))
        SavedParameters.collect(RBS::Parser.parse_signature(buffer).last, "", index)
      end
      gains.each do |row|
        key, slot = row.values_at(:method, :slot)
        types = SavedParameters.match(index[key], source.defs.fetch(key).parameters)
        return unless types.is_a?(Hash) && types[slot].is_a?(RBS::Types::Bases::Any)

        at = types[slot].location
        return unless at.source == "untyped"

        type = row.dig(:on, :type)
        return unless type && RBS::Parser.parse_type(type, require_eof: true).to_s == type

        (files[at.buffer.name] ||= []) << [at.start_pos, at.end_pos, type]
      end
      files
    end

    def apply(root, edits)
      edits.each do |path, ranges|
        file = File.join(root, path)
        raise "signature outside the copy" unless File.realpath(file).start_with?(File.realpath(root) + "/")
        text = File.read(file)
        ranges.sort.reverse_each do |first, last, type|
          raise "overlapping parameter edits" unless text[first...last] == "untyped"

          text[first...last] = type
        end
        RBS::Parser.parse_signature(text)
        File.write(file, text)
      end
    end

    def diagnostics(doc)
      doc.fetch("files").to_h do |file|
        [file.fetch("path"), file.values_at("status", "unchecked", "diagnostics")]
      end
    end

    def run(work, source, checked, rows, documents:, runner: OwnResults)
      missing = { status: "missing" }
      roots = [work, File.join(work, "parameters-on")]
      return missing unless documents && documents == roots.map { ParameterComparison.read("#{_1}/calls-after.json") }
      return missing unless rows.size == rows.uniq { _1.values_at(:method, :slot) }.size

      roots.zip(%i[off on]).each do |root, side|
        recorded = rows.to_h { |row| [row.values_at(:method, :slot), row.fetch(side)] }
        return missing unless ParameterComparison.slots("#{root}/app", source, checked) == recorded
      end
      flags = ["app", "parameters-on/app"].map { ParameterComparison.read("#{work}/#{_1}/.sigfactory/facts.json")["types_from_bodies"] }
      return missing unless flags == [false, true]

      gains = rows.select { _1.dig(:off, :status) == :untyped && _1.dig(:on, :status) == :typed }
      return { status: "unchanged" } if gains.empty?

      base = File.join(work, "app")
      edits = positions(base, source, gains)
      return missing unless edits

      Dir.mktmpdir do |dir|
        copy = File.join(dir, "app")
        FileUtils.cp_r(base, copy)
        before = runner.scarp(copy, "#{dir}/before.json", calls: true)
        return missing unless before == documents.first

        apply(copy, edits)
        expected = rows.to_h { |row| [[row[:method], row[:slot]], gains.include?(row) ? row[:on] : row[:off]] }
        return missing unless ParameterComparison.slots(copy, source, checked) == expected

        after = runner.scarp(copy, "#{dir}/after.json", calls: true)
        return { status: "diagnostics_changed" } unless diagnostics(before) == diagnostics(after)

        FileUtils.cp_r(copy, File.join(work, "control-copy")) if ENV["MEASURE_RENAMES"] == "1"
        { status: "complete", parameters: gains.size, calls: ParameterComparison.changes(before, after) }
      end
    rescue StandardError => e
      { status: "missing", reason: e.class.name }
    end
  end
end
