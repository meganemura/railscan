# frozen_string_literal: true

require "test_helper"

class TerminalLocalTest < Minitest::Test
  def test_only_a_fresh_terminal_replacement
    previous = ENV["SIGFACTORY_TERMINAL_LOCAL"]
    ENV["SIGFACTORY_TERMINAL_LOCAL"] = "1"
    Dir.mktmpdir do |root|
      Probe.write(root, "hidden.gemspec", 'Gem::Specification.new { |s| s.name = "hidden" }')
      Probe.write(root, "lib/hidden.rb", <<~SRC)
        class Hidden
          def direct(x)
            result = x ? x : 1
            result = [1]
            result
          end
          def branch(x)
            result = x ? x : 1
            result = [1] if x
            result
          end
          def input(x)
            result = x ? x : 1
            result = [result]
            result
          end
          def literal(x)
            result = [x[0]]
            result
          end
          def nested(x)
            if x
              result = x ? x : 1
            end
            result = 2
            result
          end
          def capture(x)
            result = x ? x : 1
            save = -> { result = x }
            result = [1]
            save.call
            result
          end
        end
      SRC
      status, _, err = Shop.sigfactory(root, "init")
      assert_equal 0, status, err
      File.write("#{root}/config/sigfactory.rb", "Sigfactory.types_from_bodies = true\n")
      status, _, err = Shop.sigfactory(root, "rbs")
      assert_equal 0, status, err
      sig = File.read("#{root}/sig/sigfactory/hidden.rbs")
      assert_match(/def direct: .* -> ::Array\[::Integer\]$/, sig)
      assert_match(/def nested: .* -> ::Integer$/, sig)
      %w[branch input literal capture].each do |name|
        assert_match(/def #{name}: .* -> untyped$/, sig)
      end
    end
  ensure
    ENV["SIGFACTORY_TERMINAL_LOCAL"] = previous
  end
end
