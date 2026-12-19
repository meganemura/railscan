# frozen_string_literal: true

require_relative "shop_recursive"
raise unless ENV["RAILS_ENV"] == "development" && !ENV["DATABASE_URL"]
entries = {}
writes = ["a << V", "b=a; b << V","a.push(V)","other.each { a }"].product(["other", "ParcelTicket.new","nil"], ["if other; BODY; end", "other && (BODY)", "begin; BODY; end", "1.times { BODY }","if other; 1; BODY; end","[1].each { |i| BODY }","case other; when Object; BODY; end","begin; BODY; ensure; nil; end"]).map do |edit,value,wrap|
 [edit.sub("V",value),wrap]
end
reads = ["a.each { |x| consume(x) }"]
writes.product(reads).each_with_index { |((write,wrap),read),i| entries[:"probe_#{i}"] = "a=[ParcelTicket.new]; #{write}; #{wrap.sub('BODY',read)}" }
cases = entries.values
Dir.mktmpdir do |dir|
  root = File.join(dir, "shop")
  prepare(root)
  path = "#{root}/app/services"
  File.write("#{path}/parcel_ticket.rb", "class ParcelTicket; def stamp = 1; end\n")
  File.write("#{path}/foreign_ticket.rb", "class ForeignTicket; def stamp = :original; def mark = :collision; end\n")
  source = +"class ParcelRelay\n"
  cases.each_with_index do |code,i|
    source << "  def run#{i}(other); #{code.sub('consume(', "consume_#{i}(")}; end\n"
    source << "  private def consume_#{i}(item) = item.stamp\n"
  end
  File.write("#{path}/parcel_relay.rb", source << "end\n")
  File.open("#{root}/config/sigfactory.rb", "a") { _1.puts "\nSigfactory.types_from_bodies = false" }
  exercise = lambda do
    scope = Module.new
    %w[parcel_ticket foreign_ticket parcel_relay].each { scope.module_eval(File.read("#{path}/#{_1}.rb")) }
    outside = Object.new
    def outside.each = (yield :ok) << self
    def outside.stamp = :outside
    def outside.mark = :collision
    relay = scope::ParcelRelay.new
    cases.each_index.map do |i|
      items = []
      method = relay.method("consume_#{i}")
      relay.define_singleton_method("consume_#{i}") do |item|
        throw :limit, :limit if items.size >= 5
        items << method.call(item)
      end
      catch(:limit) do
        relay.public_send("run#{i}", outside)
        items
      end
    rescue NoMethodError => error
      raise unless error.receiver.nil? && %i[stamp mark].include?(error.name)
      [error.class, error.name]
    end
  end
  actual = exercise.call
  clean = actual.map { |a| a != :limit && a.all? { _1 == 1 } }
  raise unless clean.count(true) == 24 && actual.count(:limit) == 0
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
  report, = with_libraries(root, checked, true)
  changed = exercise.call
  mismatches = cases.each_index.reject { actual[_1] == changed[_1] }
  p report
  p [report["verdict"], mismatches, mismatches.count { actual[_1].first == NoMethodError }]
  if ARGV.include?("native")
    raise unless wrong.empty? && lost.empty? && notes == later && actual == changed
    raise unless report["verdict"] == "refused" && File.read("#{path}/parcel_relay.rb") == source
  end
end
