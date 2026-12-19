# frozen_string_literal: true

require_relative "shop_recursive"
require_relative "yield_origin"

guarded = ARGV.include?("guarded")
native = ARGV.include?("native")
raise if guarded && native
protected_inputs = guarded || native
distinct = ARGV.include?("distinct")

raise unless ENV["RAILS_ENV"] == "development" && !ENV["DATABASE_URL"]
entries = {
  literal: "[ParcelTicket.new].each { |x| consume(x) }",
  direct: "a = [ParcelTicket.new]; a << other; a.each { |x| consume(x) }",
  copied: "a = [ParcelTicket.new]; b = a; b << other; a.each { |x| consume(x) }",
  during: "a = [ParcelTicket.new]; a.each { |x| consume(x); a << other if a.length == 1 }",
  captured: "a = [ParcelTicket.new]; b = a; a.each { |x| consume(x); b << other if b.length == 1 }",
  mixed: "[ParcelTicket.new, other].each { |x| consume(x) }"
}
if ARGV.include?("effects")
  require_relative "array_effect_cases"
  entries = ArrayEffectCases.probes
end
Dir.mktmpdir do |dir|
  root = File.join(dir, "shop")
  prepare(root)
  ticket = "class ParcelTicket; def stamp = 1; def alternate = 1; end\n"
  source = +"class ParcelRelay\n"
  entries.each do |label, code|
    source << "  def #{label}(other); #{code.sub("consume", "consume_#{label}")}; end\n"
    selector = distinct && label == :mixed ? :alternate : :stamp
    source << "  private def consume_#{label}(item) = item.#{selector}\n"
  end
  source << "end\n"
  File.write("#{root}/app/services/parcel_ticket.rb", ticket)
  File.write("#{root}/app/services/parcel_relay.rb", source)
  File.open("#{root}/config/sigfactory.rb", "a") { _1.puts "\nSigfactory.types_from_bodies = false" }
  outcomes = lambda do
    scope = Module.new
    scope.module_eval(File.read("#{root}/app/services/parcel_ticket.rb"))
    scope.module_eval(File.read("#{root}/app/services/parcel_relay.rb"))
    relay = scope::ParcelRelay.new
    other = Object.new
    def other.stamp = throw(:hit, :outside)
    def other.alternate = throw(:hit, :outside)
    def other.mark = throw(:hit, :collision)
    entries.keys.to_h do |label|
      result = catch(:hit) { relay.public_send(label, other); :normal }
      [label, result]
    end
  end
  original = outcomes.call
  warn original.inspect
  effects = ARGV.include?("effects")
  if effects
    raise unless original.values.first(24).count(:outside) == 12
    raise unless original.values.drop(24) == [:outside] * 5 + [:normal]
  else
    raise unless original.values == [:normal] + [:outside] * 5
  end
  regenerate(root)
  project, all = CombinedParameters.read(root)
  methods = all.select { _1.owner == "::ParcelRelay" }
  raise unless methods.size == entries.size
  tree = Steep::Source.new_parser.parse(Parser::Source::Buffer.new("relay.rb", 1, source: source))
  statuses = tree.children.last.children.select { _1.type == :def }.to_h do |definition|
    observer = :"consume_#{definition.children.first}"
    [observer.to_s, YieldOrigin.inspect_method(definition, constructor: :ParcelTicket, observer: observer)]
  end
  warn statuses.inspect
  raise unless effects || statuses.values == [:local] + [:tainted] * 5
  # The fixture has a separate private observer for each loop. Keep
  # every call and diagnostic. Only withhold its argument as evidence.
  guarded_reader = lambda do |reader|
    next reader unless guarded
    reader.singleton_class.prepend(Module.new do
      define_method(:calls) do |*args|
        raise unless File.read("#{root}/app/services/parcel_relay.rb") == source
        super(*args).map do |call|
          next call unless call.path == "app/services/parcel_relay.rb" && statuses.key?(call.name)
          next call if statuses.fetch(call.name) == :local
          raise unless call.arguments.size == 1
          call.with(arguments: [[call.arguments.first.first, "untyped"]])
        end
      end
    end)
    reader
  end
  FileUtils.mkdir_p("#{root}/sig/own_results")
  File.open("#{root}/sig/own_results/results.rbs", File::WRONLY | File::CREAT | File::EXCL) {}
  before, notes = observations(project)
  result = CombinedParameters.settle(root, methods, guarded_reader.call(project)) { guarded_reader.call(regenerate(root)) }
  warn result.inspect
  checked = CombinedParameters.read(root).first
  after, later = observations(checked)
  p [before.size, after.size, notes == later, notes.values.sum, later.values.sum]
  p before.zip(after).reject { |a, b| a == b }
  report = with_libraries(root, checked, true).first
  p report
  final = outcomes.call
  p final
  raise unless before.map(&:first) == after.map(&:first) && notes == later
  if effects
    names = result.fetch(:parameters).map { _1.fetch(:method) }
    retained = original.select { |name, _| names.include?("consume_#{name}") }
    p [retained.values.tally, original.keys.select { |name| final[name] != original[name] }]
    if native
      raise unless retained == original.select { |_, value| value == :normal }
      raise unless report["verdict"] == "refused" && original == final
    end
    next
  end
  expected = protected_inputs ? %w[consume_literal] : entries.keys.take(5).map { "consume_#{_1}" }
  raise unless result.fetch(:parameters).map { _1.fetch(:method) }.sort == expected.sort
  delta = before.zip(after).reject { |a, b| a == b }
  raise unless delta.map { _1.last.first[1].fetch("line") }.sort == (protected_inputs ? [3] : [3, 5, 7, 9, 11])
  if protected_inputs || !distinct
    raise unless report["verdict"] == "refused" && final == original
    raise unless File.read("#{root}/app/services/parcel_relay.rb") == source
    raise unless File.read("#{root}/app/services/parcel_ticket.rb") == ticket
  else
    # Sentinel for the vulnerable control only. Never accept this as
    # a passing rename in the protected experiment.
    raise unless report.values_at("verdict", "proof", "edits") == ["written", "proven", 7]
    raise unless final.values == [:normal] + [:collision] * 4 + [:outside]
  end
end
