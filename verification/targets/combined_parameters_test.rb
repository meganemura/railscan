# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require_relative "combined_parameters"

class CombinedParametersTest < Minitest::Test
  def method_for(name)
    Sigfactory::Parameters::Method.new(owner: "::Cart", name:, callers: ["::Cart"], open: nil,
      parameters: [Sigfactory::Facts::Parameter.new(kind: "req", name: "item")])
  end

  def test_regeneration_keeps_the_return_and_a_new_untyped_entry_undoes_the_argument
    Dir.mktmpdir do |root|
      FileUtils.mkdir_p(%w[lib sig/sigfactory sig/own_results].map { File.join(root, _1) })
      File.write("#{root}/Steepfile", "target :app do\n  disable_collection\n  check 'lib'\n  signature 'sig'\nend\n")
      own = "#{root}/sig/own_results/results.rbs"
      initial = "class ::Cart\n  private def key: (untyped item) -> ::String\nend\n"
      File.write(own, initial)
      file = "#{root}/sig/sigfactory/cart.rbs"
      File.write(file, "class ::Cart\n  def order: (untyped) -> untyped\n  private def count: (untyped item) -> untyped\nend\n")
      code = "#{root}/lib/cart.rb"
      text = <<~RUBY
        class Cart
          def order(other)
            key("tea")
            count("tea")
          end
          private
          def key(item) = "tea"
          def count(item) = item.size
        end
      RUBY
      File.write(code, text)
      methods = %w[key count].map { method_for(_1) }
      decide = -> { CombinedParameters.decide(Sigfactory::Project.open(root), methods, root) }
      decisions = decide.call
      assert_equal ["::String", "::String"], decisions.map(&:type)
      assert_equal decisions, CombinedParameters.write(root, methods, decisions)
      assert_includes File.read(own), "private def key: (::String item) -> ::String"
      assert_includes File.read(own), "private def count: (::String item) -> untyped"
      File.write(code, text.sub('key("tea")', 'key(other)'))
      File.write(own, initial)
      assert_equal ["count"], decide.call.map(&:method)
      File.write(code, text)
      assert_empty CombinedParameters.decide(Sigfactory::Project.open(root), [method_for("key").with(open: "external")], root)
    end
  end
end
