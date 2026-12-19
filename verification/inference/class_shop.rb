# frozen_string_literal: true

require_relative "shop_recursive"
raise unless ENV["RAILS_ENV"] == "development" && !ENV["DATABASE_URL"]
writes = ["a << value", "b.push(value)", "b << value if a.length == 1",
          "b.push(value).pop(0)", "a << value; a.pop", "a.push((b << value; ParcelTicket.new)); a.pop"]
values = ["ParcelTicket.new", "ForeignTicket.new", "other", "nil", "false"]
cases = writes.product(values)
Dir.mktmpdir do |dir|
  root = File.join(dir, "shop")
  prepare(root)
  path = "#{root}/app/services"
  File.write("#{path}/parcel_ticket.rb", "class ParcelTicket; def stamp = 1; end\n")
  File.write("#{path}/foreign_ticket.rb", "class ForeignTicket; def stamp = :original; def mark = :collision; end\n")
  source = +"class ParcelRelay\n"
  cases.each_with_index do |(write, value), i|
    source << "  def run#{i}(other); a=[ParcelTicket.new]; b=a; #{write.gsub("value", value)}; a.each { |x| consume_#{i}(x) }; end\n"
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
      items = relay.public_send("run#{i}", outside)
      items.map { |item| relay.__send__("consume_#{i}", item) }
    rescue NoMethodError => error
      raise unless [nil, false].include?(error.receiver) && %i[stamp mark].include?(error.name)
      [error.receiver, error.name]
    end
  end
  actual = exercise.call
  clean = actual.map { |a| a.all? { _1 == 1 } }
  raise unless clean.count(true) == 10
  regenerate(root)
  project, all = CombinedParameters.read(root)
  methods = all.select { _1.owner == "::ParcelRelay" }
  raise unless methods.size == cases.size
  FileUtils.mkdir_p("#{root}/sig/own_results")
  File.open("#{root}/sig/own_results/results.rbs", File::WRONLY | File::CREAT | File::EXCL) {}
  before, notes = observations(project)
  result = CombinedParameters.settle(root, methods, project) { regenerate(root) }
  warn result.inspect
  checked = CombinedParameters.read(root).first
  after, later = observations(checked)
  raise unless before.map(&:first) == after.map(&:first)
  typed = result.fetch(:parameters).to_h { [_1[:method], _1[:type]] }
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
  p [wrong, lost, wrong.map { cases[_1].last }.tally, lost.map { cases[_1].last }.tally]
  report, = with_libraries(root, checked, true)
  changed = exercise.call
  p [report["verdict"], cases.each_index.reject { actual[_1] == changed[_1] }]
  if ARGV.include?("native")
    raise unless wrong.empty? && lost.empty? && notes == later && actual == changed
    raise unless report["verdict"] == "refused" && File.read("#{path}/parcel_relay.rb") == source
  end
end
