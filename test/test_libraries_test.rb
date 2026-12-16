# frozen_string_literal: true

require_relative "test_helper"

# The libraries a test framework mixes into every test. The shop's bundle
# holds rspec-expectations and rspec-mocks in its test group, which its
# boot in development does not load. Reflect requires their entry files
# once every other fact is read, and the spec groups include the modules
# rspec-core mixes into every group.
class TestLibrariesTest < Minitest::Test
  SPEC = <<~RUBY
    RSpec.describe Order do
      it "reads the matchers and the mocks" do
        order = Order.new
        allow(order).to receive(:total).and_return(3)
        expect(order.total).to eq(3)
        expect(order).not_to be_nil
        no_such_helper
      end
    end
  RUBY

  # The step adds its own section and changes no other fact: without the
  # test group, the facts are the same but for it.
  def test_the_step_changes_no_other_fact
    Dir.mktmpdir do |with|
      Dir.mktmpdir do |without|
        [with, without].each { Shop.copy(_1, database: true) }
        File.write(File.join(without, ".bundle/config"), "#{File.read(File.join(without, ".bundle/config"))}BUNDLE_WITHOUT: \"test\"\n")
        read = [with, without].map do |dir|
          status, out, err = Shop.sigfactory(dir, "facts")
          assert_equal 0, status, [out, err].join("\n---\n")
          JSON.parse(File.read(File.join(dir, Sigfactory::Workspace::FACTS)))
        end
        found, none = read
        assert_equal [], none["test_libraries"]
        assert_equal %w[rspec-expectations rspec-mocks], found["test_libraries"].map { _1["gem"] }
        assert_equal [["RSpec::Matchers"], ["RSpec::Mocks::ExampleMethods"]], found["test_libraries"].map { _1["modules"] }
        assert_equal none.except("test_libraries"), found.except("test_libraries")
      end
    end
  end

  # Every matcher and mock the spec calls passes; the one missing name is
  # refused. Where a file names another mock framework, the mocks are not
  # mixed in, and each call of them is refused.
  def test_the_groups_answer_the_matchers_and_the_mocks
    [nil, "RSpec.configure do |config|\n  config.mock_with :mocha\nend\n"].each do |config|
      Dir.mktmpdir do |dir|
        Shop.copy(dir, database: true)
        File.write(File.join(dir, "Steepfile"), File.read(File.join(dir, "Steepfile")).sub(/^(  check .*)$/) { "#{$1}, \"spec\"" })
        FileUtils.mkdir_p(File.join(dir, "spec/models"))
        File.write(File.join(dir, "spec/models/order_spec.rb"), SPEC)
        File.write(File.join(dir, "spec/spec_helper.rb"), config) if config
        File.write(File.join(dir, "sig/rspec.rbs"), <<~RBS)
          module RSpec
            def self.describe: (*untyped) ?{ () -> untyped } -> untyped
            def self.configure: () { (untyped) -> untyped } -> untyped
          end
        RBS
        _, out, err = Shop.sigfactory(dir, "check", "--no-baseline")
        names = out.lines.grep(%r{\Aspec/}).map { _1[/does not have method `([^`]+)`/, 1] }
        assert_equal config ? %w[allow receive no_such_helper] : %w[no_such_helper], names, [out, err].join("\n---\n")
      end
    end
  end
end
