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
    ->(n) { "class Box\n  def other(*) = \"s\"\n  alias #{n} other\nend\n" },
    ->(n) { "class Box\n  send(:define_method, :#{n}) { |*| \"s\" }\nend\n" },
    ->(n) { "module Kernel\n  attr_reader :#{n}\nend\n" },
    ->(n) { "class Box < Struct.new(:#{n})\nend\n" },
    ->(n) { "class Box\n  extend Forwardable\n  def_delegator :to_s, :to_s, :#{n}\nend\n" },
    ->(n) { "module Kernel\n  delegate :#{n}, to: :itself\nend\n" },
    ->(n) { "class Box\n  undef_method :#{n}\nend\n" }
  ].freeze

  def test_with_no_definition_every_name_stays
    assert_equal Sigfactory::Raising.declarations(Sigfactory::Raising::NAMES),
                 Sigfactory::Raising.kept(["class Box\n  def m(x) = x || raise\nend\n"])
  end

  def test_a_name_written_anywhere_takes_out_that_name_alone
    Hegel.test(test_cases: 120, seed: 1524) do |tc|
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
     "eval(\"def raise(*) = 1\")\n",
     "class Box\n  attr_reader(*FIELDS)\nend\n",
     "class Box\n  delegate :name, to: :owner, prefix: kind\nend\n",
     "class Box\n  send(:define_method, verb) { 1 }\nend\n",
     "box.send(verb, value)\n",
     "class Box < Struct.new(:\"ex\#{}it\")\nend\n",
     "class Box < Data.define(*MEMBERS)\nend\n",
     "class Box < ::Struct.new(field)\nend\n"].each do |text|
      assert_equal [], Sigfactory::Raising.kept([text]), text
    end
  end

  def test_a_macro_given_literal_names_and_values_of_other_options_keeps_every_name
    text = "class Order\n  has_many :lines, -> { order(:position) }, dependent: :destroy\n  class_attribute :rate, default: Rate.new\n  delegate :total, to: :cart, prefix: true\nend\n"
    assert_equal Sigfactory::Raising.declarations(Sigfactory::Raising::NAMES), Sigfactory::Raising.kept([text])
  end

  def test_a_macro_given_a_computed_name_takes_out_every_name
    ["class Order\n  attribute name_of_it, :string\nend\n",
     "class Order\n  enum :status, STATUSES\nend\n",
     "class Order\n  enum :status, { open: 0 }, _suffix: kind\nend\n"].each do |text|
      assert_equal [], Sigfactory::Raising.kept([text]), text
    end
  end

  def test_a_block_run_on_a_class_is_no_string
    assert_equal Sigfactory::Raising.declarations(Sigfactory::Raising::NAMES),
                 Sigfactory::Raising.kept(["Box.class_eval do\n  def other = 1\nend\n"])
  end
end
