# frozen_string_literal: true

require "test_helper"
require "tmpdir"

# Research, with SIGFACTORY_WRITER_CALLS=1 under the closed-world premise:
# an attribute writer of a plain class that no checked code calls stores
# nothing, so the variable takes the types its other writes give. Any call
# of the writer's name, a symbol of it, or a class that is not plain keeps
# today's reason.
class WriterCallsTest < Minitest::Test
  def types(source, env)
    Dir.mktmpdir do |root|
      FileUtils.mkdir_p(File.join(root, "lib"))
      File.write(File.join(root, "sample.gemspec"), "Gem::Specification.new { |s| s.name = 'sample' }")
      File.write(File.join(root, "lib/sample.rb"), source)
      status, _, err = Shop.sigfactory(root, "init")
      assert_equal 0, status, err
      File.write(File.join(root, "config/sigfactory.rb"), "Sigfactory.types_from_bodies = true\n")
      begin
        env.each { |k, v| ENV[k] = v }
        status, _, err = Shop.sigfactory(root, "rbs")
      ensure
        env.each_key { ENV.delete(_1) }
      end
      assert_equal 0, status, err
      variables = JSON.parse(File.read(File.join(root, ".sigfactory/results.json"))).fetch("variables")
      variables.select { _1["owner"] == "::Box" }.to_h { [_1["name"], _1["type"]] }
    end
  end

  BOX = <<~RUBY
    class Box
      attr_accessor :size
      def initialize = @size = 1
    end
  RUBY

  ON = { "SIGFACTORY_CLOSED_WORLD" => "1", "SIGFACTORY_WRITER_CALLS" => "1" }.freeze

  def test_an_uncalled_writer_of_a_plain_class_stores_nothing
    assert_equal({ "@size" => nil }, types(BOX, { "SIGFACTORY_CLOSED_WORLD" => "1" }), "off without the switch")
    assert_equal({ "@size" => "::Integer" }, types(BOX, ON))
  end

  def test_a_call_or_a_name_of_the_writer_keeps_it_open
    [
      "class User\n  def go(b) = b.size = \"s\"\nend\n",
      "class User\n  def go(b) = (b.size, x = \"s\", 1)\nend\n",
      "class User\n  def go(b) = b.size ||= \"s\"\nend\n",
      "class User\n  def go(b) = b.public_send(:size=, \"s\")\nend\n",
      "class User\n  def go(b, n) = b.send(n, \"s\")\nend\n",
      "class User\n  def go(b, n) = b.try(n, \"s\")\nend\n",
      "class Box\n  include Comparable\nend\n",
      "class Base\nend\nclass Box < Base\nend\n"
    ].each do |tail|
      assert_equal({ "@size" => nil }, types(BOX + tail, ON), tail)
    end
  end
end
