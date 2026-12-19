# frozen_string_literal: true

require "test_helper"
require "tmpdir"

# With the switch on, a reader takes the values stored by calls of Ruby's
# own writer. With the switch off, the reader stays untyped. The gem here
# is invented.
class WriterReadsTest < Minitest::Test
  GEMSPEC = <<~RUBY
    Gem::Specification.new do |spec|
      spec.name = "crate"
      spec.version = "0.1.0"
      spec.summary = "An invented gem"
      spec.authors = ["Nobody"]
      spec.files = Dir["lib/**/*.rb"]
    end
  RUBY

  PARCEL = <<~RUBY
    class Parcel
      attr_accessor :label

      def ship
        self.label = "west"
        label
      end
    end
  RUBY

  def setup
    super
    @previous = ENV["SIGFACTORY_WRITER_READS"]
  end

  def teardown
    ENV["SIGFACTORY_WRITER_READS"] = @previous
    super
  end

  def test_the_switch_types_a_reader_whose_writer_is_called
    Dir.mktmpdir do |dir|
      File.write(File.join(dir, "crate.gemspec"), GEMSPEC)
      FileUtils.mkdir_p(File.join(dir, "lib"))
      File.write(File.join(dir, "lib/parcel.rb"), PARCEL)
      status, _out, err = Shop.sigfactory(dir, "init")
      assert_equal 0, status, err
      File.write(File.join(dir, "config/sigfactory.rb"), "Sigfactory.types_from_bodies = true\n")

      ENV["SIGFACTORY_WRITER_READS"] = nil
      status, _out, err = Shop.sigfactory(dir, "rbs")
      assert_equal 0, status, err
      off = signature(dir)
      assert_match(/def label: \(\) \?\{ \(\?\) -> untyped \} -> untyped/, off)

      ENV["SIGFACTORY_WRITER_READS"] = "1"
      status, _out, err = Shop.sigfactory(dir, "rbs")
      assert_equal 0, status, err
      on = signature(dir)
      assert_match(/def label: \(\) \?\{ \(\?\) -> untyped \} -> .*::String/, on)
      variable = JSON.parse(File.read(File.join(dir, ".sigfactory/results.json"))).fetch("variables").find { _1["name"] == "@label" }
      assert_equal "::String | nil", variable.fetch("type")
    end
  end

  def signature(dir)
    path = Dir.glob(File.join(dir, "sig/sigfactory/**/*.rbs")).find { File.read(_1).include?("def label:") }
    File.read(path)
  end
end
