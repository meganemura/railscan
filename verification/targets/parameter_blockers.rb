# frozen_string_literal: true

# A static replay of saved own inputs. Run with ruby -Ilib under the
# sigfactory bundle. Never feed these explanations back into inference.
require "sigfactory"
require "sigfactory/parameters"
require "sigfactory/scarp_project"
require "sigfactory/signatures"
require_relative "parameter_receivers"

module ParameterBlockers
  P = Sigfactory::Parameters
  module_function

  # A write anywhere in the same binding makes attribution uncertain.
  # Count nested captures but not a block's own parameter of that name.
  def bindings(text)
    found = {}
    walk = lambda do |node, method, depth, writes|
      case node
      when Prism::DefNode
        method, depth, writes = node, 0, Set.new
      when Prism::ClassNode, Prism::ModuleNode, Prism::SingletonClassNode
        method = nil
      when Prism::BlockNode, Prism::LambdaNode
        depth += 1
      when Prism::LocalVariableWriteNode, Prism::LocalVariableTargetNode,
           Prism::LocalVariableOrWriteNode, Prism::LocalVariableAndWriteNode, Prism::LocalVariableOperatorWriteNode
        writes << node.name if method && node.depth == depth
      when Prism::CallNode
        value = node.receiver
        if method && value.is_a?(Prism::LocalVariableReadNode) && value.depth == depth
          slot = ParameterReceivers.slot(method.parameters, value.name)
          if slot
            site = [*ParameterReceivers.position(node.location), node.name.to_s]
            found[site] = [method, value, slot, writes]
          end
        end
      end
      node.compact_child_nodes.each { walk.call(_1, method, depth, writes) }
    end
    tree = Prism.parse(text)
    raise "unreadable Ruby input" unless tree.success?

    walk.call(tree.value, nil, 0, nil)
    found
  end

  def argument_reasons(reasons, method, parameter, reached)
    if reached.empty?
      reasons[:no_call] = true
    else
      refusals = reached.filter_map { |call| P.types(method, [call]).to_h.dig(parameter, 1) }
      reasons[:argument] = refusals.uniq unless refusals.empty?
      refusal = P.types(method, reached).to_h.dig(parameter, 1)
      reasons[:argument] ||= [refusal] if refusal
    end
  end

  def reasons(method, parameter, calls, names, by_name)
    reached = P.reaching(method, by_name)
    reasons = {}
    reasons[:open] = method.open if method.open
    opening = P.opening(method, by_name, calls, names)
    argument_reasons(reasons, method, parameter, reached)
    reasons[:unresolved] = opening if opening && !opening.start_with?("no call the checker read reaches it,")
    reasons
  end

  # Keep missing columns sortable without turning them into a Prism
  # position. A line alone identifies neither sibling nor nested calls.
  def with_columns(entry)
    entry.merge(%w[start end].to_h do |edge|
      point = entry.fetch(edge)
      [edge, point.merge("column" => point["column"] || -1)]
    end)
  end

  # Unlike the first refusal returned by Parameters.opening, keep every
  # construction site. A separate bucket records calls on other constants
  # that the existing filter excludes, even when the call itself failed.
  def constructor_entries(method, files, names = [])
    callers = method.callers.to_set
    sites = Hash.new { |h, k| h[k] = [] }
    files.each do |file|
      Array(file["calls"]).each do |entry|
        next unless %w[new allocate].include?(entry["method_name"]) || P::BY_NAME.include?(entry["method_name"])

        entry = with_columns(entry)
        call = Sigfactory::ScarpProject.calls_from(file.merge("calls" => [entry])).first
        next unless call
        reason = if P.builds?(call, callers)
                   "indirect"
                 elsif P.by_name_on_any?(call, callers) && !P::PUBLIC_BY_NAME.include?(call.name)
                   "dynamic"
                 elsif call.name == "new"
                   if call.kind == "typed"
                     next unless call.reached.include?(P.target(method))
                     "reached"
                   elsif P.builds_another?(call, callers)
                     "other_owner"
                   else
                     "unresolved"
                   end
                 end
        next unless reason

        span = %w[start end].flat_map { |edge| entry.fetch(edge).fetch_values("line", "column") }
        sites[[call.path, *span, call.name]] << [reason, call.kind, call.receiver_type]
      end
    end
    names.each do |ref|
      literal = %w[symbol string].include?(ref.how) && ref.name == method.name
      dynamic = ref.how == "dynamic" && callers.include?(ref.owner.to_s)
      next unless literal || dynamic

      sites[[ref.path, ref.line, -1, ref.line, -1, ref.how]] << ["named", ref.how, ref.owner]
    end
    sites.sort.flat_map do |site, observations|
      ordered = observations.sort_by { _1.map(&:to_s) }.map do |reason, kind, type|
        { reason: reason, kind: kind, receiver_type: type }
      end
      if site[2].negative? || site[4].negative?
        # These are observations, not a count of distinct source positions.
        ordered.map { { site: site, unlocated: true, observations: [_1] } }
      else
        [{ site: site, observations: ordered.uniq }]
      end
    end
  end

  # Entries already group observations by their full range. An unknown
  # range cannot establish that two observations share a cause.
  def openings(entries)
    return unless entries

    pending = entries.select do |entry|
      entry.fetch(:observations).any? { %w[unresolved indirect dynamic].include?(_1.fetch(:reason)) }
    end
    unknown = pending.count { _1[:unlocated] }
    { positions: pending.size - unknown, unlocated: unknown }
  end

  def isolated?(row, constructors)
    return false unless row[:reasons]&.size == 1
    return true unless row[:name] == "initialize" && row[:reasons].key?(:unresolved)

    constructors.dig(row[:method], :openings) == { positions: 1, unlocated: 0 }
  end

  # A refusal site can have several uses, and a slot can have none.
  # Join by the full declaration, keeping outline replays separate from
  # decisions reconstructed with reflection alone.
  def full_report(root, full, facts, document)
    require_relative "full_parameter_sources"
    replay = FullParameterSources.replay(root, full, facts, document)
    return { status: "missing" } unless replay[:full]

    files = document.fetch("files").select { _1.fetch("path").end_with?(".rb") }
    paths = files.map { _1.fetch("path") }
    calls = files.flat_map { Sigfactory::ScarpProject.calls_from(_1) }
    by_name = calls.group_by(&:name)
    names = paths.flat_map { |path| P.names_in(path, File.read(File.join(root, path))) }
    index = lambda do |sources|
      writer = Sigfactory::Signatures::Writer.new(facts, Sigfactory::Declarations.new, sources)
      writer.files
      writer.own_parameters.group_by { "#{_1.owner}##{_1.name}" }
    end
    reflected = index.call([])
    outlined = index.call(Sigfactory::Workspace.new(root, contracts: []).outlines(facts, paths))
    constructors = {}
    rows = []
    FullParameters.count(full) do |name, definition, slot, type|
      next unless OwnResults::SavedParameters.unknown?(type)

      path = definition.path
      row = { method: name, path:, slot:, status: "missing" }
      rows << row
      next unless paths.include?(path) && FileUtils.compare_file(File.join(root, path), File.join(full, path))

      replayed = replay[:replayed_refusals].select { _1.values_at(:method, :path, :slot) == [name, path, slot] }
      methods = replayed.one? ? outlined[name] : reflected[name]
      next unless methods&.one?

      method = methods.first
      parameter = FullParameterSources.input(method, definition, slot) or next
      decisions = P.decide([method], calls, names).select { _1.parameter == parameter }
      next unless decisions.one? && decisions.first.reason && !decisions.first.type
      next if replayed.one? && replayed.first.values_at(:parameter, :refusal) != [parameter, decisions.first.reason]

      row.merge!(parameter:, status: replayed.one? ? "outline" : "reflection", first: decisions.first.reason,
                 reasons: reasons(method, parameter, calls, names, by_name))
      constructors[name] ||= constructor_entries(method, files, names) if method.name == "initialize"
    end
    { scope: "saved calls only, empty declarations", full: replay[:full], rows:, constructors:,
      sources: rows.map { _1[:status] }.tally, overlapping: rows.count { _1.fetch(:reasons, {}).size > 1 } }
  end

  def report(root, facts, document)
    writer = Sigfactory::Signatures::Writer.new(facts, Sigfactory::Declarations.new)
    writer.files
    methods = writer.own_parameters
    takers = methods.group_by { [_1.owner, _1.name] }
    owners = facts.namespaces.group_by { "::#{_1.name}" }
    files = document.fetch("files").select { _1.fetch("path").end_with?(".rb") }
    raise "incomplete calls" unless files.all? { _1["status"] == "typed" } && files.map { _1["path"] }.uniq.size == files.size

    texts = files.to_h { |f| [f["path"], File.read(File.join(root, f["path"]))] }
    calls = files.flat_map { Sigfactory::ScarpProject.calls_from(_1.merge("calls" => Array(_1["calls"]).map { |e| with_columns(e) })) }
    names = texts.flat_map { |path, text| P.names_in(path, text) }
    by_name = calls.group_by(&:name)
    decisions = P.decide(methods, calls, names).group_by { [_1.owner, _1.method, _1.parameter] }
    rows = files.flat_map do |file|
      path = file.fetch("path")
      refs = bindings(texts.fetch(path))
      Array(file["calls"]).filter_map do |call|
        next unless call["kind"] == "untyped" && call.dig("receiver", "node") == "lvar"
        site = call.values_at("start", "end", "method_name")
        definition, value, slot, writes = refs[site]
        next unless definition

        receiver = call.dig("receiver_chain", 0)
        context = receiver&.fetch("context", nil)
        name = definition.name.to_s
        param = value.name.to_s
        owner = context&.fetch("class_name", nil)
        row = { site: [path, *site], line: definition.location.start_line, name: name, slot: slot, parameter: param }
        row[:reassigned] = writes.include?(value.name)
        missing = row.merge(status: "missing", owner: owner)
        next missing unless owner && context["method_name"] == name && owners[owner]&.one? &&
                            receiver.values_at("start", "end") == ParameterReceivers.position(value.location)

        single = context["self_type"] == "singleton(#{owner})"
        definitions = owners[owner].first.defined_methods.select { _1.name == name && _1.singleton == single }
        next missing unless definitions.one? && definitions.first.parameters.any? { _1.name == param }

        method = definitions.first
        key = [owner, name]
        target = "#{owner}#{single ? "." : "#"}#{name}"
        if single || (method.visibility != "private" && name != "initialize")
          reasons = { outside: single ? "singleton" : method.visibility }
          reached = calls.select { _1.kind == "typed" && _1.reached.include?(target) }
          observed = P::Method.new(owner: owner, name: name, parameters: method.parameters,
                                   callers: [owner], open: nil)
          argument_reasons(reasons, observed, param, reached)
        else
          matches = decisions[[*key, param]]
          next missing unless takers[key]&.one? && matches&.one?

          reasons = reasons(takers[key].first, param, calls, names, by_name)
          row[:decision] = matches.first.to_h
        end
        reasons[:reassigned] = true if row[:reassigned]
        row.merge(method: target, status: "observed", reasons: reasons)
      end
    end
    initializers = rows.select { _1[:name] == "initialize" }.group_by { _1[:method] || "#{_1[:owner]}#initialize" }
    constructors = initializers.keys.sort.to_h do |key|
      found = takers[[key.delete_suffix("#initialize"), "initialize"]]
      group = initializers.fetch(key)
      entries = constructor_entries(found.first, files, names) if found&.one?
      [key, { status: entries ? "observed" : "missing", positions: group.size,
              slots: group.map { _1[:slot] }.uniq.size, entries: entries, openings: openings(entries) }]
    end
    # Isolated evidence is a sensitivity count, not a predicted gain.
    { scope: "saved calls only, empty declarations", sites: rows, constructors: constructors,
      isolated_sites: rows.filter_map { _1[:site] if isolated?(_1, constructors) },
      single_reason_sites: rows.filter_map { _1[:site] if _1[:reasons]&.size == 1 },
      overlap: rows.count { _1.fetch(:reasons, {}).size > 1 }, missing: rows.count { _1[:status] == "missing" } }
  end
end

if $PROGRAM_NAME == __FILE__ && ENV["SIGFACTORY_PARAMETER_BLOCKERS"] == "1" && ENV["SIGFACTORY_FULL_BLOCKERS"] != "1"
  app, facts, calls = ARGV
  puts JSON.pretty_generate(ParameterBlockers.report(app, Sigfactory::Facts.parse(File.read(facts)), JSON.parse(File.read(calls))))
end

if $PROGRAM_NAME == __FILE__ && ENV["SIGFACTORY_FULL_BLOCKERS"] == "1"
  abort "usage: parameter_blockers.rb OWN_APP FULL_APP FACTS CALLS" unless ARGV.size == 4
  root, full, facts, calls = ARGV
  puts JSON.pretty_generate(ParameterBlockers.full_report(root, full, Sigfactory::Facts.parse(File.read(facts)), JSON.parse(File.read(calls))))
end
