# frozen_string_literal: true

require_relative "formal_project"
require_relative "nominal_inputs"
require_relative "minimality"
require_relative "forward_frames"
require "sigfactory/cli"
require "scarp"
require "stringio"
require_relative "strict_rename"

def regenerate(root)
  raise unless Sigfactory::CLI.new(root:, stdout: StringIO.new).run(["rbs"]).zero?
  CombinedParameters.read(root).first
end

def observations(reader)
  files = reader.call_files(reader.checked_files)
  raise unless files.all? { _1["status"] == "typed" }
  calls = files.flat_map do |file|
    file.fetch("calls").map do |call|
      [[file.fetch("path"), *call.values_at("start", "end", "method_name")], call["kind"], call["method_decls"]]
    end
  end
  [calls, files.flat_map { |file| file.fetch("diagnostics").map { [file["path"], _1] } }.tally]
end

def with_libraries(root, project, write)
  path = "#{root}/Steepfile"
  original = File.binread(path)
  File.write(path, project.steepfile_text)
  rename(root, write, "ParcelTicket#stamp")
ensure
  File.binwrite(path, original) if original
end

def prepare(root)
  source = File.expand_path("test/fixture/shop")
  Dir.mkdir(root)
  %w[app test config bin vendor Gemfile Gemfile.lock Rakefile Steepfile].each do |name|
    FileUtils.cp_r(File.join(source, name), root)
  end
  Dir.mkdir(File.join(root, "db"))
  FileUtils.cp(File.join(source, "db/schema.rb"), File.join(root, "db"))
  Bundler.with_unbundled_env do
    env = { "RAILS_ENV" => "development", "DATABASE_URL" => nil, "BUNDLE_GEMFILE" => File.join(root, "Gemfile") }
    script = <<~RUBY
      abort unless ActiveRecord::Base.connection_db_config.database == "db/development.sqlite3"
      ActiveRecord::Schema.verbose = false
      load "db/schema.rb"
    RUBY
    system(env, "bundle", "exec", "ruby", "-r./config/environment", "-e", script, chdir: root, exception: true)
  end
end

def run_sample(root)
  scope = Module.new
  scope.module_eval(File.read("#{root}/app/services/parcel_ticket.rb"))
  scope.module_eval(File.read("#{root}/app/services/parcel_relay.rb"))
  outside = Object.new
  def outside.stamp = :other
  [true, false].map { scope::ParcelRelay.new.start(_1, outside) }
end

return unless $PROGRAM_NAME == __FILE__

raise "use an isolated development database" unless ENV["RAILS_ENV"] == "development" && !ENV["DATABASE_URL"]
ENV.fetch("TYDY")
entries = ["ParcelTicket.new", "other", "flag ? ParcelTicket.new : other", "flag ? other : ParcelTicket.new"]
index = Integer(ARGV.fetch(0, "0"))
entry = entries.fetch(index)
positive = index.zero?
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
      def start(flag, other) = carry(#{entry}, true)
      private
      def visit(item) = carry(item, false)
      def carry(payload, again)
        visit(payload) if again
        payload.stamp
      end
    end
  SRC
  File.open("#{root}/config/sigfactory.rb", "a") { _1.puts "\nSigfactory.types_from_bodies = false" }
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
  before, notes = observations(reader)
  raise unless with_libraries(root, reader, false).first["verdict"] == "refused"
  graph = NominalInputs.new(source + ticket, methods, reader.calls, path: path).extract
  claims = Inference::ResultGraph.new(graph).solve.select { |_, answer| answer.settled? }.transform_values(&:values)
  raise unless Inference::Minimality.valid?(graph, claims, Inference::Minimality.ranks(graph))
  tree = Steep::Source.new_parser.parse(Parser::Source::Buffer.new(path, 1, source: source))
  supported = ForwardFrames.check(tree, claims, constructor: :ParcelTicket, observer: :stamp)
  raise unless supported == positive
  claims = {} unless supported
  rows = CombinedParameters.evaluate(reader, methods, root)
  prior = rows.select(&:type)
  trial = rows.filter_map do |row|
    next row if row.type
    values = claims[row.method]
    row.with(type: values.first, reason: nil) if values&.one?
  end
  added = CombinedParameters.write(root, methods, trial, previous: prior)
  raise unless added.size == (positive ? 2 : 0)
  checked = regenerate(root)
  raise unless CombinedParameters.decide(checked, methods, root).to_set == trial.to_set
  after, later = observations(checked)
  raise unless before.map(&:first) == after.map(&:first)
  delta = before.zip(after).reject { |old, new| old == new }
  p [before.size, before.count { _1[1] == "typed" }, after.count { _1[1] == "typed" }, delta, notes == later]
  raise unless notes == later
  relevant = notes.keys.select { |file, _| file.start_with?("app/services/parcel_") }
  raise relevant.inspect unless relevant.empty?
  warn [index, notes.values.sum, relevant.size, outcomes].inspect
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
