# frozen_string_literal: true

require "test_helper"

# The library signatures are the slow part of reading what is declared, and
# they change only when a file the loaders read changes. A cache keyed by
# those files stands in for them, and never for anything else.
class DeclarationsTest < Minitest::Test
  STEEPFILE = <<~RUBY
    target :app do
      signature "sig"
      check "app"
    end
  RUBY

  SOURCE = <<~YAML
    source:
      type: git
      name: ruby/gem_rbs_collection
      revision: 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa'
      remote: https://example.invalid/collection.git
      repo_dir: gems
  YAML

  # A collection of one invented gem in two versions, and a lock that picks
  # one of them, as `rbs collection install` leaves it: each version beside
  # the metadata Steep checks it against.
  def collection(dir, version)
    { "1.0" => "class LanternLedger\n  def total: () -> Integer\nend\n",
      "2.0" => "class LanternLedger\n  def balance: () -> Integer\nend\n" }.each do |number, rbs|
      Probe.write(dir, ".gem_rbs_collection/lantern_ledger/#{number}/lantern_ledger.rbs", rbs)
      Probe.write(dir, ".gem_rbs_collection/lantern_ledger/#{number}/.rbs_meta.yaml", "name: lantern_ledger\nversion: '#{number}'\n#{SOURCE}")
    end
    Probe.write(dir, "rbs_collection.yaml", "sources: []\npath: .gem_rbs_collection\n")
    lock(dir, version)
    Probe.write(dir, "Steepfile", STEEPFILE)
    Probe.write(dir, "sig/app.rbs", "class Shelf\nend\n")
  end

  def lock(dir, version)
    gem = "- name: lantern_ledger\n  version: '#{version}'\n#{SOURCE.gsub(/^/, "  ")}"
    Probe.write(dir, "rbs_collection.lock.yaml", "---\npath: \".gem_rbs_collection\"\ngems:\n#{gem}")
  end

  def read(dir, cache: File.join(dir, ".railscan/cache/declarations.json"))
    libraries = Railscan::Project.new(dir).libraries("sig/railscan/x.rbs")
    Railscan::Declarations.read(dir, libraries, cache: cache)
  end

  # What the loaders' own walk gives, added in the order it gives it: the
  # app's files first, then each library file.
  def walked(dir, libraries)
    declarations = Railscan::Declarations.new
    Railscan::Declarations.app_files(dir).each do |path|
      buffer = RBS::Buffer.new(name: Pathname(path), content: File.read(File.join(dir, path), encoding: "UTF-8"))
      declarations.add(Railscan::Declarations.parse(buffer), app: true)
    end
    libraries.each { |loader| loader.each_signature { |_s, _p, _b, decls, _d| declarations.add(decls) } }
    declarations
  end

  def test_the_cache_holds_what_the_loaders_read
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir)
      libraries = Railscan::Project.new(dir).libraries("sig/railscan/x.rbs")
      expected = walked(dir, libraries)
      cache = File.join(dir, ".railscan/cache/declarations.json")
      # Thousands of classes: a failure names the read, not its contents.
      assert expected == Railscan::Declarations.read(dir, libraries), "a read without the cache differs"
      assert expected == Railscan::Declarations.read(dir, libraries, cache: cache), "the read that wrote the cache differs"
      assert File.file?(cache)
      assert expected == Railscan::Declarations.read(dir, libraries, cache: cache), "the read from the cache differs"
    end
  end

  def test_a_read_with_the_same_files_takes_the_cache
    Dir.mktmpdir do |dir|
      collection(dir, "1.0")
      read(dir)
      cache = File.join(dir, ".railscan/cache/declarations.json")
      written = JSON.parse(File.read(cache, encoding: "UTF-8"))
      written["entries"]["LanternLedger"]["members"] << %w[instance planted]
      File.write(cache, JSON.generate(written))
      assert read(dir).member?("LanternLedger", :instance, "planted")
    end
  end

  def test_a_changed_lock_reads_the_libraries_again
    Dir.mktmpdir do |dir|
      collection(dir, "1.0")
      assert read(dir).member?("LanternLedger", :instance, "total")
      lock(dir, "2.0")
      declared = read(dir)
      assert declared.member?("LanternLedger", :instance, "balance")
      refute declared.member?("LanternLedger", :instance, "total")
    end
  end

  def test_a_changed_library_file_reads_the_libraries_again
    Dir.mktmpdir do |dir|
      collection(dir, "1.0")
      read(dir)
      Probe.write(dir, ".gem_rbs_collection/lantern_ledger/1.0/lantern_ledger.rbs", "class LanternLedger\n  def due: () -> Integer\nend\n")
      declared = read(dir)
      assert declared.member?("LanternLedger", :instance, "due")
      refute declared.member?("LanternLedger", :instance, "total")
    end
  end

  # The app's own files are read every time, and win over nothing in the
  # cache: a class the app declares is declared whatever the cache holds.
  def test_the_apps_own_files_are_never_cached
    Dir.mktmpdir do |dir|
      collection(dir, "1.0")
      refute read(dir).declared?("Crate")
      Probe.write(dir, "sig/app.rbs", "class Crate\nend\n")
      declared = read(dir)
      assert declared.declared?("Crate")
      refute declared.declared?("Shelf")
    end
  end

  def test_a_cache_that_does_not_parse_is_read_again
    Dir.mktmpdir do |dir|
      collection(dir, "1.0")
      Probe.write(dir, ".railscan/cache/declarations.json", "{")
      assert read(dir).member?("LanternLedger", :instance, "total")
      assert_equal "*\n", File.read(File.join(dir, ".railscan/cache/.gitignore"))
    end
  end
end
