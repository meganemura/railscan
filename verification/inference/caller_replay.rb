# frozen_string_literal: true

# Context sensitivity control in a disposable shop with no app RBS.
# The only changed expression is the constructor input. Never infer that
# an open application has just the callers in this fixture.
require "sigfactory"
require "sigfactory/cli"
require "scarp"
require "tmpdir"
require "stringio"

module CallerDelta
  module_function

  def inspect_row(row)
    files = row.fetch(:files)
    raise "lost file" unless files.all? { _1.fetch("status") == "typed" }
    calls = files.flat_map do |file|
      file.fetch("calls").map do |call|
        [[file.fetch("path"), *call.values_at("start", "end", "method_name")], call.fetch("kind") == "typed"]
      end
    end
    counts = {}
    row.fetch(:decisions).each do |kind, decisions|
      fields = case kind
               when "methods" then %w[owner singleton name]
               when "variables" then %w[owner name]
               when "parameters" then %w[owner method parameter]
               else raise "unknown decision"
               end
      counts[kind] = decisions.map { |r| [r.values_at(*fields), r["type"]] }
    end
    counts["calls"] = calls
    counts
  end

  def diagnostics(row)
    row.fetch(:files).flat_map do |file|
      file.fetch("diagnostics").map { |entry| [file.fetch("path"), entry] }
    end.tally
  end

  def excess(left, right)
    left.flat_map { |key, n| [key] * [n - right.fetch(key, 0), 0].max }
  end

  def compare(rows)
    initial = inspect_row(rows.first)
    rows.map do |row|
      delta = inspect_row(row).to_h do |kind, entries|
        old = initial.fetch(kind)
        raise "position mismatch" unless entries.map(&:first) == old.map(&:first)
        changes = entries.zip(old).filter_map do |(key, value), (_, prior)|
          next if value == prior
          raise "regression or type replacement" if prior
          [key, value]
        end
        [kind, { total: entries.size, typed: entries.count(&:last), gains: changes }]
      end
      old_diags = diagnostics(rows.first)
      diags = diagnostics(row)
      delta.merge(added: excess(diags, old_diags), removed: excess(old_diags, diags))
    end
  end
end

module CallerReplay
  module_function

  def prepare(root)
    source = File.expand_path("../../test/fixture/shop", __dir__)
    Dir.mkdir(root)
    %w[app test config bin vendor Gemfile Gemfile.lock Rakefile Steepfile].each do |name|
      FileUtils.cp_r(File.join(source, name), root)
    end
    Dir.mkdir(File.join(root, "db"))
    FileUtils.cp(File.join(source, "db/schema.rb"), File.join(root, "db"))
    File.open(File.join(root, "config/sigfactory.rb"), "a") { _1.puts "\nSigfactory.types_from_bodies = true" }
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

  def measure(root)
    log = StringIO.new
    cli = Sigfactory::CLI.new(root:, stdout: log)
    raise "generation failed" unless cli.run(["rbs"]).zero?
    project, facts, = cli.send(:prepare, frozen: true)
    raise "missing models" unless facts && facts.models.size == 8
    files = project.call_files(project.checked_files)
    raise "unread file" unless files.all? { _1["status"] == "typed" }
    decisions = JSON.parse(File.read(File.join(root, Sigfactory::Workspace::RESULTS)))
    { files:, decisions: decisions.except("key"), rounds: log.string.lines.grep(/^typed /) }
  end

  def run
    raise "use RAILS_ENV=development without DATABASE_URL" unless ENV["RAILS_ENV"] == "development" && !ENV["DATABASE_URL"]
    Dir.mktmpdir do |d|
      root = File.join(d, "shop")
      prepare(root)
      path = File.join(root, "test/support/constructor_input.rb")
      raise "existing source" if File.exist?(path)
      # All arms contain the same calls, including both lookups.
      rows = ["external", "customer", "flag ? customer : external", "external"].map do |arg|
        File.write(path, <<~SRC)
          class ConstructorInput
            def run(flag, external)
              customer = Customer.first!
              input = #{arg}
              Checkout.new(input)
              Restock.new(input)
              nil
            end
          end
        SRC
        result = measure(root)
        warn [arg, result[:rounds]].inspect
        result
      end
      raise "stale decisions" unless rows.first.except(:rounds) == rows.last.except(:rounds)
      delta = CallerDelta.compare(rows)
      { delta:, rounds: rows.map { _1[:rounds] }, diagnostics: rows.first[:files].sum { _1["diagnostics"].length } }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  result = CallerReplay.run
  puts JSON.pretty_generate(result)
  abort "new diagnostics" if result.fetch(:delta).any? { !_1.fetch(:added).empty? }
end
