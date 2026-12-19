# frozen_string_literal: true

require_relative "shop_recursive"
require_relative "admissible_frames"

raise "use an isolated development database" unless ENV["RAILS_ENV"] == "development" && !ENV["DATABASE_URL"]
ENV.fetch("TYDY")
mode = ARGV.fetch(0)
raise unless %w[optional bypass envelope].include?(mode)
positive = mode != "bypass"
Dir.mktmpdir do |d|
  root = File.join(d, "shop")
  prepare(root)
  FileUtils.mkdir_p("#{root}/app/services")
  File.write("#{root}/app/services/parcel_ticket.rb", <<~SRC)
    class ParcelTicket
      def stamp = 1
    end
  SRC
  File.write("#{root}/app/services/parcel_relay.rb", <<~SRC)
    class ParcelRelay
      def start(flag, other)
        if flag
          carry(nil, #{mode == "optional"})
        else
          carry(ParcelTicket.new, true)
        end
      end
      private
      def visit(item) = carry(item, false)
      def carry(payload, again)
        visit(payload) if again
        payload&.stamp
      end
    end
  SRC
  File.open("#{root}/config/sigfactory.rb", "a") { _1.puts "\nSigfactory.types_from_bodies = false" }
  # This is a closed fixture, not a test for arbitrary external callers.
  # Capture both roots before checking. Do not accept an extra file even
  # if the checker discovers it on the next round.
  snapshots = %w[app test].to_h { |dir| [dir, SourceSnapshot.new("#{root}/#{dir}", [])] }
  intact = lambda do |reader|
    paths = reader.checked_files
    snapshots.all? do |dir, snapshot|
      snapshot.matches?(paths.grep(%r{\A#{dir}/}).map { _1.delete_prefix("#{dir}/") })
    end
  end
  regenerate(root)
  project, all = CombinedParameters.read(root)
  methods = all.select { _1.owner == "::ParcelRelay" }
  raise unless methods.map(&:name).sort == %w[carry visit]
  path = "app/services/parcel_relay.rb"
  source = File.read("#{root}/#{path}")
  ticket = File.read("#{root}/app/services/parcel_ticket.rb")
  own = "#{root}/sig/own_results/results.rbs"
  FileUtils.mkdir_p(File.dirname(own))
  File.open(own, File::WRONLY | File::CREAT | File::EXCL) {}
  baseline = CombinedParameters.settle(root, methods, project) { regenerate(root) }
  warn baseline.inspect
  raise unless baseline.fetch(:parameters).map { _1[:parameter] } == ["again"]
  outcomes = run_sample(root)
  reader = CombinedParameters.read(root).first
  raise unless intact.call(reader)
  before, notes = observations(reader)
  raise unless with_libraries(root, reader, false).first["verdict"] == "refused"
  graph = NullableInputs.new(source + ticket, methods, reader.calls, path: path).extract
  claims = Inference::ResultGraph.new(graph).solve.select { |_, answer| answer.settled? }.transform_values(&:values)
  raise unless Inference::Minimality.valid?(graph, claims, Inference::Minimality.ranks(graph))
  tree = Steep::Source.new_parser.parse(Parser::Source::Buffer.new(path, 1, source: source))
  supported = NullableFrames.check(tree, claims, constructor: :ParcelTicket, observer: :stamp)
  raise unless supported == (mode == "optional")
  if mode == "envelope"
    evidence = AdmissibleFrames.new(tree, constructor: :ParcelTicket, observer: :stamp).validate(claims)
    raise unless evidence && evidence.reachable["visit"] == Set["::ParcelTicket"]
    warn evidence.inspect
    supported = true
  end
  warn [mode, claims, supported].inspect
  raise unless outcomes == [nil, 1]
  calls = reader.calls
  edges = calls.select { |call| %w[carry visit].include?(call.name) }
  raise unless edges.size == 4
  edges.each do |missing|
    begin
      NullableInputs.new(source + ticket, methods, calls.reject { _1.equal?(missing) }, path: path).extract
      raise "missing edge accepted"
    rescue NominalInputs::Unsupported
      next
    end
  end
  # A projection losing the correlation cannot prove the visit input.
  claims = {} unless supported
  rows = CombinedParameters.evaluate(reader, methods, root)
  prior = rows.select(&:type)
  trial = rows.filter_map do |row|
    next row if row.type
    values = claims[row.method]
    row.with(type: Sigfactory::Results.union(values.to_a), reason: nil) if values && !values.empty?
  end
  added = CombinedParameters.write(root, methods, trial, previous: prior)
  raise unless added.size == (positive ? 2 : 0)
  checked = regenerate(root)
  sources = {}
  decisions = CombinedParameters.evaluate(checked, methods, root, sources: sources).select(&:type)
  warn [trial, decisions, sources].inspect
  raise unless decisions.to_set == trial.to_set && intact.call(checked)
  raise unless NullableInputs.new(source + ticket, methods, checked.calls, path: path).extract == graph
  sources.each do |decision, supplied|
    expected = edges.select { _1.name == decision.method }.map { [_1.path, _1.line] }.sort
    raise unless supplied.map { |file, line, _| [file, line] }.sort == expected
    raise unless Sigfactory::Results.union(supplied.map(&:last)) == decision.type
  end
  extra = "#{root}/app/services/sub_relay.rb"
  File.open(extra, File::CREAT | File::WRONLY | File::EXCL) do |file|
    file.puts "class SubRelay < ParcelRelay; def carry(x, flag); super(foreign, false); end; end"
  end
  raise if intact.call(checked)
  File.unlink(extra)
  raise unless intact.call(checked)
  after, later = observations(checked)
  raise unless before.map(&:first) == after.map(&:first)
  delta = before.zip(after).reject { |old, new| old == new }
  p [before.size, before.count { _1[1] == "typed" }, after.count { _1[1] == "typed" }, delta, notes == later]
  raise unless notes == later
  relevant = notes.keys.select { |file, _| file.start_with?("app/services/parcel_") }
  raise relevant.inspect unless relevant.empty?
  warn [mode, notes.values.sum, relevant.size, outcomes].inspect
  if positive
    raise unless delta.one? && delta.first.last.last == ["::ParcelTicket#stamp"]
  else
    raise unless delta.empty?
  end

  original = File.read("#{root}/sig/sigfactory/parcel_ticket.rbs")
  report, edits = with_libraries(root, checked, true)
  raise unless run_sample(root) == outcomes
  unless positive
    raise unless report["verdict"] == "refused" && File.read("#{root}/#{path}") == source
    raise unless File.read("#{root}/app/services/parcel_ticket.rb") == ticket
    raise unless File.read("#{root}/sig/sigfactory/parcel_ticket.rbs") == original
    puts report.inspect
    next
  end
  raise report.inspect unless report.values_at("verdict", "proof", "assumptions", "blockers") == ["written", "proven", 0, 0]
  raise unless edits.size == 3
  raise unless File.read("#{root}/#{path}") == source.sub("stamp", "mark")
  raise unless File.read("#{root}/app/services/parcel_ticket.rb") == ticket.sub("stamp", "mark")
  raise unless File.read("#{root}/sig/sigfactory/parcel_ticket.rbs") == original.sub("stamp", "mark")
  puts report.inspect
  scope = Module.new
  scope.module_eval(File.read("#{root}/app/services/parcel_ticket.rb"))
  scope.module_eval(File.read("#{root}/#{path}"))
  raise unless scope::ParcelRelay.new.start(false, nil) == 1
end
