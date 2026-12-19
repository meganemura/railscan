# frozen_string_literal: true

require_relative "shop_recursive"
require_relative "admissible_frames"
require_relative "export_kernel"

class MeasuredFrames < NullableFrames
  def projection
    enter(:start, [:external, :external])
    @inputs.reject { |slot, _| slot == "start" }
  end
end

raise unless ENV["RAILS_ENV"] == "development" && !ENV["DATABASE_URL"]
expand = ARGV[1] == "envelope"
collision = { "shared" => true, "distinct" => false }.fetch(ARGV.fetch(0))
groups = [
  %w[parcel Parcel carry visit stamp],
  ["baggage", "Baggage", "divert", "return_item", collision ? "stamp" : "label_box"]
]
Dir.mktmpdir do |dir|
  root = File.join(dir, "shop")
  prepare(root)
  groups.each do |file, prefix, carry, visit, observer|
    File.write("#{root}/app/services/#{file}_ticket.rb", <<~SRC)
      class #{prefix}Ticket
        def #{observer} = 1
      end
    SRC
    File.write("#{root}/app/services/#{file}_relay.rb", <<~SRC)
      class #{prefix}Relay
        def start(flag, other)
          if flag
            #{carry}(nil, #{file == "parcel"})
          else
            #{carry}(#{prefix}Ticket.new, true)
          end
        end
        private
        def #{visit}(item) = #{carry}(item, false)
        def #{carry}(payload, again)
          #{visit}(payload) if again
          payload&.#{observer}
        end
      end
    SRC
  end
  File.open("#{root}/config/sigfactory.rb", "a") { _1.puts "\nSigfactory.types_from_bodies = false" }
  snapshots = %w[app test].to_h { |path| [path, SourceSnapshot.new("#{root}/#{path}", [])] }
  regenerate(root)
  project, all = CombinedParameters.read(root)
  methods = all.select { |m| groups.any? { |g| m.owner == "::#{g[1]}Relay" } }
  raise unless methods.size == 4
  FileUtils.mkdir_p("#{root}/sig/own_results")
  File.open("#{root}/sig/own_results/results.rbs", File::WRONLY | File::CREAT | File::EXCL) {}
  base = CombinedParameters.settle(root, methods, project) { regenerate(root) }
  warn base.inspect
  raise unless base.fetch(:parameters).map { _1[:parameter] } == %w[again again]
  extract = lambda do |reader|
    snapshots.each do |path, snapshot|
      raise unless snapshot.matches?(reader.checked_files.grep(%r{\A#{path}/}).map { _1.delete_prefix("#{path}/") })
    end
    equations = {}
    proofs = {}
    calls = reader.calls
    groups.each do |file, prefix, relay, forward, observer|
      path = "app/services/#{file}_relay.rb"
      source = File.read("#{root}/#{path}")
      ticket = File.read("#{root}/app/services/#{file}_ticket.rb")
      own = methods.select { _1.owner == "::#{prefix}Relay" }
      graph = NullableInputs.new(source + ticket, own, calls, path: path).extract
      raise unless (graph.keys & equations.keys).empty?
      equations.merge!(graph)
      tree = Steep::Source.new_parser.parse(Parser::Source::Buffer.new(path, 1, source: source))
      opts = { constructor: "#{prefix}Ticket".to_sym, observer: observer.to_sym }
      actual = MeasuredFrames.new(tree, **opts).projection
      if expand
        permitted = Inference::ResultGraph.new(graph).solve.transform_values(&:values)
        proof = AdmissibleFrames.new(tree, **opts).validate(permitted, relay: relay.to_sym, forward: forward.to_sym)
        raise unless proof && proof.reachable == actual
        warn proof.inspect
        proofs.merge!(proof.permitted)
      else
        proofs.merge!(actual)
      end
    end
    [equations, proofs]
  end
  reader = CombinedParameters.read(root).first
  before, notes = observations(reader)
  raise unless with_libraries(root, reader, false).first["verdict"] == "refused"
  graph, proofs = extract.call(reader)
  selection = Inference::ExportKernel.select(graph, proofs)
  warn selection.inspect
  raise unless selection.claims.keys.sort == (expand ? graph.keys.sort : %w[carry visit])
  rows = CombinedParameters.evaluate(reader, methods, root)
  trial = rows.filter_map do |row|
    next row if row.type
    values = selection.claims[row.method]
    row.with(type: Sigfactory::Results.union(values.to_a), reason: nil) if values
  end
  raise unless CombinedParameters.write(root, methods, trial, previous: rows.select(&:type)).size == (expand ? 4 : 2)
  checked = regenerate(root)
  raise unless extract.call(checked) == [graph, proofs]
  raise unless CombinedParameters.decide(checked, methods, root).to_set == trial.to_set
  after, later = observations(checked)
  raise unless notes == later && before.map(&:first) == after.map(&:first)
  delta = before.zip(after).reject { |a, b| a == b }
  p [before.size, before.count { _1[1] == "typed" }, after.count { _1[1] == "typed" }, delta, notes.values.sum]
  expected_targets = [["::ParcelTicket#stamp"]]
  expected_targets << ["::BaggageTicket##{groups.last.last}"] if expand
  raise unless delta.map { _1.last.last }.sort == expected_targets.sort
  blocked = collision && !expand
  read_files = lambda do
    Dir.glob("{app,test,sig}/**/*.{rb,rbs}", base: root).to_h { |file| [file, File.binread("#{root}/#{file}")] }
  end
  expected = read_files.call
  unless blocked
    %w[app/services/parcel_relay.rb app/services/parcel_ticket.rb sig/sigfactory/parcel_ticket.rbs].each do |file|
      original = expected.fetch(file)
      raise unless original.scan("stamp").one?
      expected[file] = original.sub("stamp", "mark")
    end
  end
  raise unless run_sample(root) == [nil, 1]
  baggage = lambda do
    scope = Module.new
    %w[ticket relay].each { |name| scope.module_eval(File.read("#{root}/app/services/baggage_#{name}.rb")) }
    [true, false].map { scope::BaggageRelay.new.start(_1, nil) }
  end
  raise unless baggage.call == [nil, 1]
  report, edits = with_libraries(root, checked, true)
  raise unless baggage.call == [nil, 1]
  raise unless read_files.call == expected
  renamed = blocked ? CombinedParameters.read(root).first : regenerate(root)
  calls, diagnostics = observations(renamed)
  raise unless diagnostics == notes && calls.size == after.size
  changed = after.zip(calls).reject { |a, b| a == b }
  if blocked
    raise unless changed.empty?
  else
    raise unless changed.one? && changed.first.last.last == ["::ParcelTicket#mark"]
  end
  p report
  if blocked
    raise unless report["verdict"] == "refused"
    raise unless extract.call(checked) == [graph, proofs]
  else
    raise unless report.values_at("verdict", "proof", "assumptions", "blockers") == ["written", "proven", 0, 0]
    raise unless edits.size == 3 && run_sample(root) == [nil, 1]
  end
end
