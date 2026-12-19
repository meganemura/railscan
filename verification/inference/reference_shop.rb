# frozen_string_literal: true

require_relative "shop_recursive"
raise unless ENV["RAILS_ENV"] == "development" && !ENV["DATABASE_URL"]
    patterns = [
      "a=[ParcelTicket.new].push(V)",
      "a=[ParcelTicket.new].tap { |b| b << V }",
      "b=[a]; b.first << V",
      "b=a.clear; b << V",
      "b=a.reverse!; b << V",
      "b=a.dup; b << V",
      "b=[a]; a=[ParcelTicket.new]; b.first << V",
      "b=a.tap { |a| a << V }; b.pop",
      "b=[a]; b[0]=[ParcelTicket.new]; b.first << V",
      "b=[[ParcelTicket.new]]; b[0]=a; b.first << V",
      "b=[a]; b.clear; b << [ParcelTicket.new]; a << V; b.first.pop",
      "b=[a]; c=b.first; c << V",
      "b=[a]; b[0] << V",
      "b=[a]; b.last << V",
      "b=[a]; c=b; c.first << V",
      "b=[a]; b.replace([a]); b.first << V",
      "b=[a]; c=b.dup; c.first << V",
      "b=[a]; c=b.pop; c << V",
    ]
cases = patterns.product(["other", "ParcelTicket.new", "ForeignTicket.new", "nil", "false"])
Dir.mktmpdir do |dir|
  root = File.join(dir, "shop")
  prepare(root)
  path = "#{root}/app/services"
  File.write("#{path}/parcel_ticket.rb", "class ParcelTicket; def stamp = 1; end\n")
  File.write("#{path}/foreign_ticket.rb", "class ForeignTicket; def stamp = :original; def mark = :collision; end\n")
  source = +"class ParcelRelay\n"
  cases.each_with_index do |(pattern, value), i|
    source << "  def run#{i}(other); a=[ParcelTicket.new]; #{pattern.sub('V',value)}; a.each { |x| consume_#{i}(x) }; end\n"
    source << "  private def consume_#{i}(item) = item.stamp\n"
  end
  File.write("#{path}/parcel_relay.rb", source << "end\n")
  File.open("#{root}/config/sigfactory.rb", "a") { _1.puts "\nSigfactory.types_from_bodies = false" }
  exercise = lambda do
    scope = Module.new
    %w[parcel_ticket foreign_ticket parcel_relay].each { scope.module_eval(File.read("#{path}/#{_1}.rb")) }
    outside = Object.new
    def outside.stamp = :outside
    def outside.mark = :collision
    relay = scope::ParcelRelay.new
    cases.each_index.map do |i|
      items = []
      method = relay.method("consume_#{i}")
      relay.define_singleton_method("consume_#{i}") do |item|
        throw :limit, :limit if items.size >= 5
        items << (!item ? :falsy : method.call(item))
      end
      catch(:limit) do
        relay.public_send("run#{i}", outside)
        items
      end
    end
  end
  actual = exercise.call
  clean = actual.map { |a| a != :limit && a.all? { _1 == 1 } }
  raise unless clean.count(true) == 34 && actual.count(:limit) == 0
  warn clean.tally.inspect
  regenerate(root)
  project, all = CombinedParameters.read(root)
  methods = all.select { _1.owner == "::ParcelRelay" }
  raise unless methods.size == cases.size
  FileUtils.mkdir_p("#{root}/sig/own_results")
  File.open("#{root}/sig/own_results/results.rbs", File::WRONLY | File::CREAT | File::EXCL) {}
  before, notes = observations(project)
  result = CombinedParameters.settle(root, methods, project) { regenerate(root) }
  warn result.inspect
  regenerate(root) if result[:status] == "unchanged"
  checked = CombinedParameters.read(root).first
  after, later = observations(checked)
  raise unless before.map(&:first) == after.map(&:first)
  typed = result.fetch(:parameters, []).to_h { [_1[:method], _1[:type]] }
  wrong = []
  lost = []
  cases.each_index do |i|
    value = typed["consume_#{i}"]
    if clean[i]
      lost << i unless value == "::ParcelTicket"
    elsif value
      wrong << i
    end
  end
  p [before.size, notes.values.sum, later.values.sum, notes == later, typed.values.tally]
  p [wrong.size, lost.size, wrong.map { cases[_1].last }.tally, lost.map { cases[_1].last }.tally]
  report, = with_libraries(root, checked, true)
  changed = exercise.call
  p [report["verdict"], cases.each_index.reject { actual[_1] == changed[_1] }]
  if ARGV.include?("native")
    raise unless wrong.empty? && lost.empty? && notes == later && actual == changed
    raise unless report["verdict"] == "refused" && File.read("#{path}/parcel_relay.rb") == source
  end
end
