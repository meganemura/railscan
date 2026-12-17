# frozen_string_literal: true

# Compare two copies of the same input. The gem's body switch also
# infers results and variables, so a changed call is a difference
# between settings, not a gain attributed to a single parameter.
require_relative "parameter_receivers"

module OwnResults
  module ParameterComparison
    module_function

    def read(path) = JSON.parse(File.read(path))

    def enable(copy)
      File.open(File.join(copy, "config/sigfactory.rb"), "a") do |file|
        file.puts "\nSigfactory.types_from_bodies = true"
      end
      %w[facts rbs].each do |command|
        output, ok = OwnResults.sh(copy, "bundle", "exec", "sigfactory", command)
        raise "sigfactory #{command} failed: #{output}" unless ok
      end
      raise "body inference is off" unless read("#{copy}/.sigfactory/facts.json").fetch("types_from_bodies")
    end

    # Keep the off run's keys, including slots without a declaration.
    # The decision file also covers methods outside the checked files.
    def slots(root, source, checked)
      rows = {}
      SavedParameters.count(root, source.defs, checked) do |key, inputs, result|
        inputs.each do |input|
          type = result.is_a?(Hash) ? result.fetch(input) : result
          rows[[key, input]] = if type.is_a?(Symbol)
                                 { status: type == :untyped ? :untyped : :missing, reason: type }
                               elsif SavedParameters.unknown?(type)
                                 { status: :untyped }
                               else
                                 { status: :typed, type: type.to_s }
                               end
        end
      end
      rows
    end

    def calls(document)
      document.fetch("files").flat_map do |file|
        Array(file["calls"]).map do |call|
          site = [file.fetch("path"), call.fetch("start"), call.fetch("end"), call["method_name"]]
          [site, call.fetch("kind")]
        end
      end
    end

    # Multiple calls at one site do not have a unique counterpart.
    def changes(before, after)
      left, right = [before, after].map { calls(_1).group_by(&:first) }
      (left.keys | right.keys).filter_map do |site|
        a, b = [left, right].map { |side| side.fetch(site, []).map(&:last).sort }
        next if a == b && a.one?
        { site: site, off: a, on: b, paired: a.one? && b.one? }
      end
    end

    # The gem can take over results previously supplied by the probe.
    # Keep the two producers separate even when both emit the same type.
    def effects(work, other)
      absent = { status: "missing", parameter_only_gain: nil }
      flags = [work, other].map { read("#{_1}/app/.sigfactory/facts.json")["types_from_bodies"] }
      return { status: "off", parameter_only_gain: nil } if flags == [false, false]
      return absent unless flags == [false, true]

      before, after = [work, other].map { read("#{_1}/typed.json") }
      results = read("#{other}/app/.sigfactory/results.json")
      counts = {}
      %w[methods ivars].each do |key|
        a, b = before[key], after[key]
        rows = results[key == "methods" ? "methods" : "variables"]
        return absent unless a.is_a?(Hash) && b.is_a?(Hash) && rows.is_a?(Array)
        return absent unless rows.all? { _1.is_a?(Hash) && _1.key?("type") }

        counts[key] = { probe_changes: (a.keys | b.keys).count { |name| a[name] != b[name] },
                        gem_acceptances: rows.count { _1["type"] } }
      end
      changed = counts.values.any? { _1.values.any?(&:positive?) }
      { status: changed ? "concurrent" : "unchanged", parameter_only_gain: nil, producers: counts }
    rescue Errno::ENOENT, JSON::ParserError
      absent
    end

    def compare(work, other, source, checked, documents: nil)
      saved = [work, other].map { read("#{_1}/calls-after.json") }
      raise "different final calls" if documents && documents != saved

      before, after = saved
      paths = ->(doc) { doc.fetch("files").map { _1.fetch("path") }.grep(/\.rb\z/).sort }
      raise "different checked files" unless paths[before] == paths[after]
      paths[before].each do |path|
        raise "different Ruby input" unless FileUtils.compare_file("#{work}/app/#{path}", "#{other}/app/#{path}")
      end
      off, on = [work, other].map { slots("#{_1}/app", source, checked) }
      rows = off.map { |id, value| { method: id.first, slot: id.last, off: value, on: on.fetch(id) } }
      owners = off.keys.map(&:first).to_set
      decisions = read("#{other}/app/.sigfactory/results.json").fetch("parameters").select do |row|
        owners.include?("#{row.fetch("owner")}##{row.fetch("method")}")
      end
      accepted, refused = decisions.partition { _1["type"] }
      tally = ->(side) { side.values.map { _1.fetch(:status) }.tally(typed: 0, untyped: 0, missing: 0) }
      by_name = decisions.group_by { ["#{_1.fetch("owner")}##{_1.fetch("method")}", _1.fetch("parameter")] }
      counts = { typed: 0, refused: 0, unobserved: 0, missing: 0, gained: 0 }
      rows.each do |row|
        key = row.fetch(:method)
        names = source.defs.fetch(key).parameter_names
        name = names[row.fetch(:slot)]
        matches = by_name.fetch([key, name], [])
        state = row.dig(:on, :status)
        if state == :untyped
          refused_here = name && names.values.count(name) == 1 && matches.one? &&
                         !matches.first["type"] && !matches.first["reason"].to_s.empty?
          state = refused_here ? :refused : :unobserved
        end
        counts[state] += 1
        counts[:gained] += 1 if state == :typed && row.dig(:off, :status) == :untyped
        row[:outcome] = state
      end
      result = { status: "complete", outcomes: counts, effects: effects(work, other), total: rows.size, off: tally[off], on: tally[on], slots: rows,
        decisions: { accepted: accepted, refused: refused },
        untyped_calls: [before, after].map { OwnResults.untyped_calls(_1) }, calls: changes(before, after) }
      # Set SIGFACTORY_PARAMETER_CONTROL=1 to isolate new parameter types.
      if ENV["SIGFACTORY_PARAMETER_CONTROL"] == "1"
        require_relative "parameter_control"
        result[:control] = ParameterControl.run(work, source, checked, rows, documents: documents)
      end
      result
    end

    # Bind both reports to the final Scarp documents from these two
    # invocations. A saved file alone cannot identify its producer.
    def save(work, other, source, checked, documents)
      FileUtils.rm_f(File.join(work, "parameter-receivers.json"))
      File.write("#{work}/parameter-comparison.json", JSON.generate(status: "missing"))
      raise "missing final calls" unless documents
      result = compare(work, other, source, checked, documents:)
      File.write("#{work}/parameter-comparison.json", JSON.pretty_generate(result))
      receivers = ParameterReceivers.report(work, documents:)
      File.write("#{work}/parameter-receivers.json", JSON.pretty_generate(receivers))
    end

    def run(app, work, source, checked, before)
      other = File.join(work, "parameters-on")
      output = File.join(work, "parameter-comparison.json")
      FileUtils.rm_f(File.join(work, "parameter-receivers.json"))
      File.write(output, JSON.generate(status: "missing"))
      raise "body inference already on" if read("#{work}/app/.sigfactory/facts.json").fetch("types_from_bodies")

      after = nil
      OwnResults.run(app, other, bodies: true) { |document| after = document }
      save(work, other, source, checked, [before, after])
    end
  end
end
