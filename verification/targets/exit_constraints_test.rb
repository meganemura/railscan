# frozen_string_literal: true

# Exercise normal exits and rejected evidence without booting Rails.
require "minitest/autorun"
require "hegel"
require_relative "own_results"
require_relative "exit_constraints"

class ExitConstraintsTest < Minitest::Test
  include Hegel::Syntax::Methods

  def solve(body)
    tree = Prism.parse("def pick(x); #{body}; end")
    assert_empty tree.errors
    file = { "path" => "cart.rb", "status" => "typed" }
    OwnResults::ExitConstraints.new(".", { "files" => [file] }).solve("cart.rb", tree.value.statements.body.first)&.last
  end

  def test_unknown_is_not_an_absent_else
    assert_equal "(::Integer | nil)", solve("1 unless x")
    assert_equal "(nil | ::String | ::Integer)", solve('return if x; case x; when 1; @a = "a"; else 2; end')
    assert_equal "::String", solve('x[0] = "fruit"')
    assert_equal "(false | true)", solve("if x; return false; else true; end")
    Hegel.test(test_cases: 30, seed: 54) do |tc|
      n = tc.draw(integers(min_value: 1, max_value: 10))
      arms = (1..n).map { |i| "when #{i}; #{i}" }
      assert_equal "::Integer", solve("case x; #{arms.join('; ')}; else 0; end")
      arms[tc.draw(integers(min_value: 0, max_value: n - 1))] += "; x"
      assert_nil solve("case x; #{arms.join('; ')}; else 0; end")
    end
  end

  def test_escapes_external_values_and_conditional_writes
    ['return x if x; 1', 'x.each { return x }; 1', 'x&.label = "a"', 'x ||= 1',
     'begin; 1; ensure; return x; end', 'return *x', 'x ? 1 : !x', 'eval(x); 1',
     'if x; return x; 1; else 2; end', 'x[0] = x', 'x.foo = 1, 2'].each do |body|
      assert_nil solve(body), body
    end
  end

  def test_losing_one_call_cannot_be_paid_for_by_another
    doc = ->(*calls) { { "files" => [{ "path" => "cart.rb", "calls" => calls }] } }
    call = { "kind" => "typed", "method_decls" => ["::Cart#cost"], "return_type" => "::Integer" }
    open_call = call.merge("return_type" => "untyped")
    check = OwnResults::ExitConstraints.method(:preserves?)
    assert check.call(doc[open_call], doc[call])
    refute check.call(doc[call], doc[open_call])
    refute check.call(doc[call, open_call], doc[call, call.merge("kind" => "error")])
    refute check.call(doc[call], doc[call.merge("start" => { "line" => 1 })])
  end
end

# The usual probe has no fallthrough mismatch when all arms return.
# Only signature regeneration is substituted, to isolate the checker.
class ExitComparisonTest < Minitest::Test
  def test_all_returns_reach_the_caller_and_a_changed_check_rolls_back
    Dir.mktmpdir do |work|
      app = "#{work}/shop"
      FileUtils.mkdir_p("#{app}/app")
      FileUtils.mkdir_p("#{app}/sig/sigfactory")
      File.write("#{app}/Steepfile", <<~FILE)
        target :shop do
          signature "sig"
          check "app"
        end
      FILE
      File.write("#{app}/app/cart.rb", <<~SRC)
        class Cart
          def pack(x)
            return if x.nil?
            if x
              return "a"
            else
              return "b"
            end
          end
          def count(x)
            pack(x)&.size
          end
        end
      SRC
      file = "#{app}/sig/sigfactory/cart.rbs"
      original = <<~RBS
        class ::Cart
          def pack: (untyped x) -> untyped
          def count: (untyped x) -> untyped
        end
      RBS
      File.write(file, original)
      runner = OwnResults.dup
      runner.define_singleton_method(:sh) do |dir, *cmd|
        next OwnResults.sh(dir, *cmd) unless cmd.last == "rbs"

        members = File.read("#{dir}/sig/own_results/results.rbs").scan(/def (\w+):/).flatten
        File.write(file, original.lines.reject { |line| members.any? { line.include?("def #{_1}:") } }.join)
        ["", true]
      end
      source = OwnResults::Source.new(app)
      typed = {}
      assert_equal 0, runner.round(app, work, source, typed, {}, 1).first
      before = runner.scarp(app, "#{work}/calls-after.json", calls: true)
      changed = Marshal.load(Marshal.dump(before))
      changed["files"].first["diagnostics"] << { "code" => "extra" }
      assert_same changed, runner.solve_exits(app, work, source, typed, {}, changed)
      assert_empty typed
      assert_equal original, File.read(file)
      after = runner.solve_exits(app, work, source, typed, {}, before)
      assert_equal({ "::Cart#pack" => "(nil | ::String)" }, typed.transform_values(&:last))
      assert_equal 2, OwnResults.untyped_calls(before)
      assert_equal 1, OwnResults.untyped_calls(after)
      assert_equal ["::String#size"], after["files"].flat_map { Array(_1["calls"]) }.find { _1["method_name"] == "size" }["method_decls"]
    end
  end
end

# A call record can survive a declaration change in an incremental
# client. Rebuild the proof against the current declaration each time.
class ExitDependencyTest < Minitest::Test
  def test_retract_and_recover_at_the_same_call
    Dir.mktmpdir do |app|
      FileUtils.mkdir_p("#{app}/app")
      FileUtils.mkdir_p("#{app}/sig/sigfactory")
      File.write("#{app}/app/cart.rb", "class Cart\n def label(x)\n x ? title : 'none'\n end\nend")
      source = OwnResults::Source.new(app)
      call = { "method_name" => "title", "start" => { "line" => 3, "column" => 5 },
               "end" => { "line" => 3, "column" => 10 }, "kind" => "typed",
               "return_type" => "::String", "method_decls" => ["::Cart#title"] }
      doc = { "files" => [{ "path" => "app/cart.rb", "status" => "typed", "calls" => [call] }] }
      types = %w[::String untyped ::String].map do |type|
        File.write("#{app}/sig/sigfactory/cart.rbs", <<~RBS)
          class ::Cart
            def label: (untyped) -> untyped
            def title: () -> #{type}
          end
        RBS
        reader = OwnResults::ExitConstraints.new(app, doc)
        reader.proposals(source, OwnResults.skeleton(app).first, {}).dig("::Cart#label", 1)
      end
      assert_equal ["::String", nil, "::String"], types
    end
  end

  class Basket
    def initialize
      @rows = { a: { name: "pear" } }
    end

    def each
      @rows.each do |_, row|
        @row = row
        yield self
      end
    end

    def name = @row[:name]
  end

  def test_the_return_of_each_exposes_a_writable_alias
    basket = Basket.new
    names = []
    shared = basket.each { |item| names << item.name }
    shared[:a] = { name: false }
    basket.each { |item| names << item.name }
    assert_equal ["pear", false], names

    method = Prism.parse("def name = @row[:name]").value.statements.body.first
    doc = { "files" => [{ "path" => "cart.rb", "status" => "typed" }] }
    assert_nil OwnResults::ExitConstraints.new(".", doc).solve("cart.rb", method)
  end
end
