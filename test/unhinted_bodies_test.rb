# frozen_string_literal: true

# A def the skeleton declares untyped is checked against untyped, which
# solves a type variable of the call its body ends with to untyped. The
# research switch SIGFACTORY_UNHINTED_BODIES has the rounds read such a
# body with no type expected of it.
require "test_helper"
require "tmpdir"
require "hegel"

class UnhintedBodiesTest < Minitest::Test
  include Hegel::Syntax::Methods

  def test_the_switch_types_a_tail_call_from_its_block
    original = ENV["SIGFACTORY_UNHINTED_BODIES"]
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      File.write(File.join(dir, Sigfactory::Init::CONFIG), "\nSigfactory.types_from_bodies = true\n", mode: "a")
      File.write("#{dir}/app/models/basket.rb", <<~RUBY)
        class Basket
          def labels
            [1, 2].map { _1.to_s }
          end

          def guarded(flag)
            return [] if flag
            [1, 2].map { _1.to_s }
          end
        end
      RUBY
      results = [nil, "1", nil].map do |flag|
        ENV["SIGFACTORY_UNHINTED_BODIES"] = flag
        status, _, error = Shop.sigfactory(dir, "rbs")
        assert_equal 0, status, error
        File.readlines("#{dir}/sig/sigfactory/basket.rbs").grep(/def (labels|guarded):/).map(&:strip)
      end
      assert_equal results[0], results[2]
      assert results[1].any? { _1.end_with?("-> ::Array[::String]") && _1.start_with?("def labels") }, results[1].inspect
      refute results[0].any? { _1.end_with?("-> ::Array[::String]") }, results[0].inspect
      # A `return` would be checked against void, so that def keeps the hint.
      assert_equal results[0].grep(/guarded/), results[1].grep(/guarded/)
    end
  ensure
    ENV["SIGFACTORY_UNHINTED_BODIES"] = original
  end

  def test_the_note_goes_on_the_named_def_lines_and_moves_nothing
    Hegel.test(test_cases: 40, seed: 11) do |tc|
      count = tc.draw(integers(min_value: 1, max_value: 6))
      commented = tc.draw(arrays(booleans, min_size: count, max_size: count))
      text = (0...count).map { |i| "def m#{i}#{" # keep" if commented[i]}\n  #{i}\nend\n" }.join
      lines = (0...count).map { 1 + (3 * _1) }
      noted = Sigfactory::Implements.unhinted(text, lines)
      assert_equal text.lines.size, noted.lines.size
      text.lines.zip(noted.lines).each_with_index do |(before, after), index|
        assert after.start_with?(before.chomp)
        def_index = index / 3
        expected = index % 3 == 0 && !commented[def_index]
        assert_equal expected, after.include?("@type return: void"), after
      end
    end
  end

  def test_returning_defs_names_each_def_whose_body_holds_a_return
    text = <<~RUBY
      def plain
        1
      end

      def early(flag)
        return 0 if flag
        1
      end

      def nested
        [1].each { |x| return x }
      end
    RUBY
    assert_equal [5, 10], Sigfactory::Implements.returning_defs(text)
  end
end
