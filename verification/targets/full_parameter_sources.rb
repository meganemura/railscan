# frozen_string_literal: true

# Explain refusals for signatures whose owners were absent from saved
# reflection. A replay on saved calls is not a new inference round.
require_relative "full_parameters"
require "sigfactory"
require "sigfactory/workspace"
require "sigfactory/scarp_project"

module FullParameterSources
  KINDS = { required: "req", optional: "opt", keyword: "keyreq", optional_keyword: "key" }.freeze

  def self.input(method, definition, key)
    kind, position = key
    expected = KINDS[kind] or return
    inputs = method.parameters.select { _1.kind == expected }
    if position.is_a?(Integer)
      offset = kind == :optional ? definition.parameters.count { |slot, _| slot == :required } : 0
      name = definition.positional_names[offset + position]
      return unless name && inputs[position]&.name == name.to_s
    else
      name = position
    end
    name.to_s if inputs.one? { _1.name == name.to_s }
  end

  # Keep the first decision made by the gem separate from the refusal
  # replay and its additional blockers. Never fill a missing observation.
  def self.compare(root, replay, decisions)
    by_slot = replay.fetch(:rows).group_by { _1.values_at(:method, :path, :slot) }
    direct = decisions.group_by { ["#{_1.fetch("owner")}##{_1.fetch("method")}", _1.fetch("parameter")] }
    rows = []
    counts = FullParameters.count(root) do |name, definition, slot, type, id|
      next unless OwnResults::SavedParameters.unknown?(type)

      row = { id:, method: name, slot:, status: "missing" }
      rows << row
      parameter = definition.parameter_names[slot]
      next unless parameter && definition.parameter_names.values.count(parameter) == 1

      matches = by_slot[[name, definition.path, slot]]
      next unless matches&.one? && matches.first[:parameter] == parameter

      saved = matches.first
      row.merge!(parameter:, source: saved[:status], replay_first: saved[:first], replay_reasons: saved[:reasons])
      found = direct[[name, parameter]]
      next unless found&.one? && found.first["type"].nil? && found.first["reason"].is_a?(String)
      next if found.first["reason"].empty? || !saved[:first]

      row[:direct_first] = found.first["reason"]
      row[:status] = row[:direct_first] == saved[:first] ? "same" : "different"
    end
    return { status: "missing" } unless counts && counts == replay[:full]

    { status: "compared", counts: rows.map { _1[:status] }.tally, rows: }
  end

  def self.measure(app, facts, records)
    return { status: "missing" } unless facts["types_from_bodies"] == true && records.is_a?(Array)

    require_relative "parameter_blockers"
    require "tmpdir"
    Dir.mktmpdir do |dir|
      document = OwnResults.scarp(app, "#{dir}/calls.json", calls: true)
      full = ParameterBlockers.full_report(app, app, Sigfactory::Facts.parse(JSON.generate(facts)), document)
      compare(app, full, records)
    end
  end

  def self.replay(root, full, facts, document)
    files = document.fetch("files").select { _1.fetch("path").end_with?(".rb") }
    paths = files.map { _1.fetch("path") }
    raise "incomplete calls" unless files.all? { _1["status"] == "typed" } && paths.uniq.size == paths.size

    sources = Sigfactory::Workspace.new(root, contracts: []).outlines(facts, paths)
    outlines = sources.group_by { "::#{_1.name}" }
    writer = Sigfactory::Signatures::Writer.new(facts, Sigfactory::Declarations.new, sources)
    writer.files
    methods = writer.own_parameters
    by_name = methods.group_by { "#{_1.owner}##{_1.name}" }
    reflected = facts.namespaces.map { "::#{_1.name}" }.to_set
    calls = files.flat_map { Sigfactory::ScarpProject.calls_from(_1) }
    names = paths.flat_map { |path| Sigfactory::Parameters.names_in(path, File.read(File.join(root, path))) }
    decisions = Sigfactory::Parameters.decide(methods, calls, names).group_by { [_1.owner, _1.method, _1.parameter] }
    rows = []
    counts = FullParameters.count(full) do |name, definition, key, type|
      next unless OwnResults::SavedParameters.unknown?(type)
      next unless paths.include?(definition.path) && by_name[name]&.one?
      next unless FileUtils.compare_file(File.join(root, definition.path), File.join(full, definition.path))

      method = by_name.fetch(name).first
      next if reflected.include?(method.owner)
      declared = outlines.fetch(method.owner, []).flat_map(&:defined_methods)
      next unless declared.one? { !_1.singleton && _1.name == method.name && _1.parameters == method.parameters }

      parameter = input(method, definition, key) or next
      matches = decisions[[method.owner, method.name, parameter]]
      next unless matches&.one? && matches.first.reason && !matches.first.type

      rows << { method: name, path: definition.path, slot: key, parameter:, refusal: matches.first.reason }
    end
    { full: counts, replayed_refusals: rows }
  end
end

if $PROGRAM_NAME == __FILE__ && ENV["SIGFACTORY_FULL_PARAMETER_SOURCES"] == "1"
  abort "usage: full_parameter_sources.rb OWN_APP FULL_APP FACTS CALLS" unless ARGV.size == 4
  root, full, facts, calls = ARGV
  puts JSON.pretty_generate(FullParameterSources.replay(root, full, Sigfactory::Facts.parse(File.read(facts)), JSON.parse(File.read(calls))))
end
