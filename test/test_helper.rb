# frozen_string_literal: true

require "minitest/autorun"
require "railscan"
require "fileutils"
require "json"
require "open3"
require "rbconfig"
require "tmpdir"

# The invented app under test/fixture/shop, its committed facts, and the
# ways a test reaches it: as files, as a booted app, or through exe/railscan.
module Shop
  DIR = File.expand_path("fixture/shop", __dir__)
  EXE = File.expand_path("../exe/railscan", __dir__)
  LIB = File.expand_path("../lib", __dir__)
  STUB = File.expand_path("support/rails.rbs", __dir__)

  # What railscan never copies: the database, logs, and the installed
  # collection, which a copy links to instead.
  LEFT_OUT = %w[db/development.sqlite3 log tmp .gem_rbs_collection].freeze

  def self.facts = @facts ||= Railscan::Facts.load(File.join(DIR, Railscan::Workspace::FACTS))

  # Booting the app needs its bundle, and type checking it needs the Rails
  # signatures of its collection. Neither is there in a fresh checkout.
  def self.missing
    return @missing if defined?(@missing)

    bundled = Bundler.with_unbundled_env do
      system(RbConfig.ruby, "-S", "bundle", "check", chdir: DIR, out: File::NULL, err: File::NULL)
    end
    @missing =
      if !bundled then "the fixture's bundle is not installed (cd test/fixture/shop && bundle install)"
      elsif !File.directory?(File.join(DIR, ".gem_rbs_collection"))
        "the fixture's RBS collection is not installed (cd test/fixture/shop && BUNDLE_GEMFILE=../../../Gemfile bundle exec rbs collection install --frozen)"
      end
  end

  # Skips a test that needs the booted fixture, or fails it when
  # RAILSCAN_FIXTURE=required says the fixture must be there.
  def self.require!(test)
    reason = missing or return
    test.flunk("RAILSCAN_FIXTURE=required, but #{reason}") if ENV["RAILSCAN_FIXTURE"] == "required"
    test.skip(reason)
  end

  # A copy of the fixture to change, with the collection linked rather
  # than copied. With a database, the copy can boot.
  def self.copy(dir, database: false)
    Dir.children(DIR).each do |entry|
      next if LEFT_OUT.include?(entry)

      FileUtils.cp_r(File.join(DIR, entry), dir)
    end
    FileUtils.rm_f(Dir[File.join(dir, "db/*.sqlite3*")])
    collection = File.join(DIR, ".gem_rbs_collection")
    File.symlink(collection, File.join(dir, ".gem_rbs_collection")) if File.directory?(collection)
    load_schema(dir) if database
    dir
  end

  def self.load_schema(dir)
    output, status = Bundler.with_unbundled_env do
      Open3.capture2e(RbConfig.ruby, "bin/rails", "db:schema:load", chdir: dir)
    end
    raise "db:schema:load failed in #{dir}:\n#{output}" unless status.success?
  end

  # Runs exe/railscan in dir as a user would, in railscan's own bundle.
  # Returns the exit status, stdout, and stderr.
  def self.railscan(dir, *args)
    out, err, status = Open3.capture3(RbConfig.ruby, "-I", LIB, EXE, *args, chdir: dir)
    [status.exitstatus, out, err]
  end
end

# A scratch project that type checks Ruby against the signatures of the
# shop's committed facts, the fixture's value classes, and the stand-in for
# the Rails signatures, so it needs neither the app nor the network.
module Probe
  STEEPFILE = <<~RUBY
    target :app do
      signature "sig"
      check "app"
      library "date", "bigdecimal"
    end
  RUBY

  # Each diagnostic Steep reports on the given Ruby, as railscan prints it.
  def self.check(ruby, rbs: "", facts: Shop.facts)
    Dir.mktmpdir do |dir|
      Railscan::Signatures.of(facts).each { write(dir, File.join("sig/railscan", _1), _2) }
      write(dir, "sig/rails.rbs", File.read(Shop::STUB))
      write(dir, "sig/values.rbs", File.read(File.join(Shop::DIR, "sig/values.rbs")))
      write(dir, "sig/probe.rbs", rbs)
      write(dir, "app/probe.rb", ruby)
      write(dir, "Steepfile", STEEPFILE)
      Railscan::Project.new(dir).diagnostics.map do |diagnostic, call|
        (call ? Railscan::Diagnosis.rewrite(diagnostic, call, facts) : diagnostic)
      end
    end
  end

  def self.write(dir, path, text)
    FileUtils.mkdir_p(File.dirname(File.join(dir, path)))
    File.write(File.join(dir, path), text)
  end
end
