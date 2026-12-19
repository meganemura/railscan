# frozen_string_literal: true

require "test_helper"
require "hegel"
require "sigfactory/raising"

# The bot of Kernel#raise, exit, abort, and throw says a call never
# returns only while no checked text defines a method of that name.
class RaisingTest < Minitest::Test
  include Hegel::Syntax::Methods

  # Each way a text can define a method of a name, wherever it lands.
  FORMS = [
    ->(n) { "module Kernel\n  def #{n}(*) = \"s\"\nend\n" },
    ->(n) { "module Kernel\n  def self.#{n}(*) = \"s\"\nend\n" },
    ->(n) { "module Kernel\n  module_function\n  def #{n}(*) = \"s\"\nend\n" },
    ->(n) { "module Quit\n  def #{n}(*) = \"s\"\nend\nclass Box\n  prepend Quit\nend\n" },
    ->(n) { "class Box\n  def m\n    extend(Module.new { def #{n}(*) = \"s\" })\n  end\nend\n" },
    ->(n) { "class Box\n  define_method(:#{n}) { |*| \"s\" }\nend\n" },
    ->(n) { "class Box\n  define_singleton_method(\"#{n}\") { |*| \"s\" }\nend\n" },
    ->(n) { "class Box\n  def other(*) = \"s\"\n  alias_method :#{n}, :other\nend\n" },
    ->(n) { "class Box\n  def other(*) = \"s\"\n  alias #{n} other\nend\n" }
  ].freeze

  def test_with_no_definition_every_name_stays
    assert_equal Sigfactory::Raising.declarations(Sigfactory::Raising::NAMES),
                 Sigfactory::Raising.kept(["class Box\n  def m(x) = x || raise\nend\n"])
  end

  def test_a_definition_of_a_name_takes_out_that_name_alone
    Hegel.test(test_cases: 80, seed: 1524) do |tc|
      name = tc.draw(sampled_from(Sigfactory::Raising::NAMES))
      form = tc.draw(sampled_from(FORMS))
      kept = Sigfactory::Raising.kept(["class Plain\nend\n", form.(name)])

      assert_equal Sigfactory::Raising.declarations(Sigfactory::Raising::NAMES - [name]), kept
    end
  end

  def test_a_name_the_text_does_not_write_out_takes_out_every_name
    ["class Box\n  define_method(\"ex\" + \"it\") { |*| 1 }\nend\n",
     "class Box\n  alias_method name_of_it, :other\nend\n",
     "module Kernel\n  class_eval(\"def exit(*) = 1\")\nend\n",
     "eval(\"def raise(*) = 1\")\n"].each do |text|
      assert_equal [], Sigfactory::Raising.kept([text]), text
    end
  end

  def test_a_block_run_on_a_class_is_no_string
    assert_equal Sigfactory::Raising.declarations(Sigfactory::Raising::NAMES),
                 Sigfactory::Raising.kept(["Box.class_eval do\n  def other = 1\nend\n"])
  end
end
