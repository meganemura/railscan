# frozen_string_literal: true

# Check how Project follows a returned local through straight-line code.
# The checker supplies the types. Only the last write to this name can
# carry a lost branch to the return.

require "test_helper"
require "hegel"

class LocalResultsTest < Minitest::Test
  include Hegel::Syntax::Methods

  def test_only_calls_that_supply_the_result_explain_the_unknown_input
    project = Sigfactory::Project.new(File.expand_path("../..", __dir__))
    Hegel.test(test_cases: 50, seed: 91) do |tc|
      left, right = tc.draw(arrays(sampled_from(%w[known first second]), min_size: 2, max_size: 2))
      write = tc.draw(sampled_from(["", "@parcel = ", "parcel = "]))
      body = Parser::Ruby33.parse("earlier; #{write}if condition; #{left}; else; #{right}; end")
      evidence = ->(call) { [call.children[1] != :known, false] }
      actual = project.send(:unknown_input, body, evidence)
      name = [left, right].find { _1 != "known" }
      if name
        assert_equal "result of `#{name}` on line 1", actual
      else
        assert_nil actual
      end
    end
  end

  # A call that gives back its block's value is untyped when the block's
  # value is, so the input named is the one inside the block. A block whose
  # value is known leaves the call itself named, and so does a call with no
  # block.
  def test_a_block_call_names_the_input_its_block_ends_with
    project = Sigfactory::Project.new(File.expand_path("../..", __dir__))
    Hegel.test(test_cases: 50, seed: 17) do |tc|
      inner = tc.draw(sampled_from(%w[known lost]))
      shape = tc.draw(sampled_from(["Box.wrap do\nprep\n%s\nend", "wrap { %s }", "wrap(%s)"]))
      body = Parser::Ruby33.parse(format(shape, inner))
      evidence = ->(call) { [call.children[1] != :known && call.children[1] != :prep, false] }
      actual = project.send(:unknown_input, body, evidence)
      block = !shape.start_with?("wrap(")
      if block && inner == "lost"
        assert_equal "result of `lost` on line #{[shape.count("\n"), 1].max}", actual
      else
        assert_equal "result of `wrap` on line 1", actual
      end
    end
  end

  # Model a checker that keeps bool on the join even when the last arm
  # can be any value.
  class Typing
    def type_of(node:)
      node.type == :lvar && node.children.first == :item ? "untyped" : "bool"
    end
  end

  def test_only_the_last_write_to_the_returned_local_matters
    project = Sigfactory::Project.new(File.expand_path("../..", __dir__))
    Hegel.test(test_cases: 50, seed: 23) do |tc|
      writes = tc.draw(arrays(sampled_from(%w[value other]), min_size: 1, max_size: 12))
      writes.unshift("value")
      lines = writes.map do |name|
        arm = tc.draw(sampled_from(%w[item true]))
        "#{name} = sale || (open && #{arm})"
      end
      ending = tc.draw(sampled_from(["value", "@sale = value"]))
      root = Parser::Ruby33.parse(["def pick(item, sale, open)", *lines, ending, "end"].join("\n"))
      parents = project.send(:parents_of, root)
      expected = lines.fetch(writes.rindex("value")).include?("item")
      assert_equal expected, project.send(:untyped_part?, root.children.last, Typing.new, parents)
    end
  end
end
