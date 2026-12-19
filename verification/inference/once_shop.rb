# frozen_string_literal: true

require_relative "shop_recursive"
raise unless ENV["RAILS_ENV"] == "development" && !ENV["DATABASE_URL"]
negative = ARGV.include?("negative")
cases = ["a << V", "b=a; b << V", "a.push(V)"].product(
  ["other", "nil", "ParcelTicket.new"], ["1.times { BODY }", "[1].each { |i| BODY }"]
).map do |edit, value, wrap|
  "#{edit.sub("V", value)}; #{wrap.sub("BODY", "a.replace([ParcelTicket.new]); READ")}"
end
cases[-1] = "1.times { nil; READ; if a.length == 1; a << other; redo; end }" if negative
Dir.mktmpdir do |dir|
  root = File.join(dir, "shop")
  prepare(root)
  path = "#{root}/app/services"
  File.write("#{path}/parcel_ticket.rb", "class ParcelTicket; def stamp = 1; end\n")
  File.write("#{path}/foreign_ticket.rb", "class ForeignTicket; def stamp = :original; def mark = :collision; end\n")
  source = +"class ParcelRelay\n"
  cases.each_with_index do |pattern, i|
    source << "  def run#{i}(other); a=[ParcelTicket.new]; #{pattern.sub("READ", "a.each { |x| consume_#{i}(x) }")}; end\n"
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
  raise unless clean.count(true) == (negative ? 17 : 18) && actual.count(:limit) == 0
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
  p [wrong.size, lost.size, wrong.map { cases[_1] }.tally, lost.map { cases[_1] }.tally]
  report, edits = with_libraries(root, checked, true)
  p report
  changed = exercise.call
  raise unless actual == changed && notes == later
  if report["verdict"] == "written"
    raise if negative
    raise unless report.values_at("proof", "assumptions", "blockers") == ["proven", 0, 0]
    raise unless edits.size == 20 && File.read("#{path}/parcel_relay.rb") == source.gsub("item.stamp", "item.mark")
    raise unless File.read("#{path}/parcel_ticket.rb") == "class ParcelTicket; def mark = 1; end\n"
    raise unless File.read("#{path}/foreign_ticket.rb").include?("def stamp = :original")
    final, diagnostics = observations(regenerate(root))
    p [final.size, diagnostics.values.sum, diagnostics == notes]
    raise unless final.size == before.size && diagnostics == notes
  else
    raise unless report["verdict"] == "refused" && File.read("#{path}/parcel_relay.rb") == source
  end
  if ARGV.include?("native")
    raise unless wrong.empty? && lost.empty?
    raise unless report["verdict"] == (negative ? "refused" : "written")
  end
end
