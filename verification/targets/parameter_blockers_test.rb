# frozen_string_literal: true

require "minitest/autorun"
require_relative "parameter_blockers"

class ParameterBlockersTest < Minitest::Test
  P = Sigfactory::Parameters

  def test_a_first_refusal_does_not_hide_another_gate
    input = Sigfactory::Facts::Parameter.new(kind: "req", name: "v")
    method = P::Method.new(owner: "::Cart", name: "pack", parameters: [input], callers: ["::Cart"], open: "override")
    assert_equal "override", P.decide([method], [], []).first.reason
    assert_equal({ open: "override", no_call: true }, ParameterBlockers.reasons(method, "v", [], [], {}))
    call = P::Call.new(path: "a.rb", line: 2, name: "pack", kind: "typed", receiver: nil,
                       receiver_type: nil, reached: ["::Cart#pack"], arguments: [["int", "::Integer"]],
                       keywords: {}, spread: nil)
    reasons = ->(m, calls) { ParameterBlockers.reasons(m, "v", calls, [], calls.group_by(&:name)) }
    assert_equal({ open: "override" }, reasons[method, [call]])
    assert_empty reasons[method.with(open: nil), [call]]
    assert_equal [:open, :argument], reasons[method, [call.with(arguments: [["lvar", "untyped"]])]].keys
    assert_equal "override", P.decide([method], [call], []).first.reason
  end

  def test_binding_and_shadowing
    rows = ParameterBlockers.bindings(<<~RUBY)
      def save(v, other)
        [1].each { |other| other.size; other = 2 }
        [1].each { v = 1 }
        v.size; other.size
      end
    RUBY
    assert_equal 2, rows.size
    first, last = rows.values
    assert_equal ["required", 0], first[2]
    assert_equal ["required", 1], last[2]
    assert_includes first.last, :v
    refute_includes last.last, :other
  end

  def test_constructor_sites
    method = P::Method.new(owner: "::Cart", name: "initialize", parameters: [], callers: ["::Cart"], open: nil)
    unknown = { "start" => { "line" => 1, "column" => 2 }, "end" => { "line" => 1, "column" => 10 },
                "method_name" => "new", "kind" => "untyped", "receiver" => { "node" => "send" },
                "receiver_type" => "untyped" }
    failed = unknown.merge("kind" => "no_method", "receiver" => { "node" => "const" },
                           "receiver_type" => "singleton(::Other)")
    typed = unknown.merge("kind" => "typed", "method_decls" => ["::Cart.new"])
    calls = [unknown, unknown, failed, typed, typed.merge("method_decls" => ["::Other.new"]),
             unknown.merge("method_name" => "allocate")]
    examine = ->(list) { ParameterBlockers.constructor_entries(method, [{ "path" => "a.rb", "calls" => list }]) }
    rows = examine[calls]
    assert_equal rows, examine[calls.reverse]
    assert_equal 2, rows.size
    assert_equal ["indirect"], rows.first[:observations].map { _1[:reason] }
    assert_equal [%w[other_owner no_method], %w[reached typed], %w[unresolved untyped]],
                 rows.last[:observations].map { _1.values_at(:reason, :kind) }
    assert_equal ["unresolved"], examine[[failed.merge("receiver_type" => "singleton(::Cart)")]].first[:observations].map { _1[:reason] }
  end

  def test_unlocated_calls_are_never_paired_by_order
    method = P::Method.new(owner: "::Cart", name: "initialize", parameters: [], callers: ["::Cart"], open: nil)
    examine = ->(list) { ParameterBlockers.constructor_entries(method, [{ "path" => "a.rb", "calls" => list }]) }
    ["Cart.new; x.new", "x.new; Cart.new", "Cart.new(x.new)"].each do |source|
      nodes = []
      walk = lambda do |node|
        nodes << node if node.is_a?(Prism::CallNode) && node.name == :new
        node.compact_child_nodes.each { walk.call(_1) }
      end
      walk.call(Prism.parse(source).value)
      calls = nodes.map do |node|
        loc = node.location
        { "method_name" => "new", "kind" => node.receiver.slice == "Cart" ? "typed" : "untyped",
          "method_decls" => ["::Cart.new"], "start" => { "line" => 1, "column" => loc.start_column },
          "end" => { "line" => 1, "column" => loc.end_column } }
      end
      assert_equal 2, examine[calls].size
      calls.each { _1["start"].delete("column"); _1["end"]["column"] = -1 }
      rows = examine[calls]
      assert_equal rows, examine[calls.reverse]
      assert_equal 2, rows.size
      assert rows.all? { _1[:unlocated] && _1[:site][2] == -1 }
      assert_equal %w[reached unresolved], rows.map { _1[:observations].first[:reason] }
      assert_equal 4, examine[calls * 2].size
    end
  end
end

class ConstructorOpeningsTest < Minitest::Test
  def test_one_reason_can_require_several_independent_fixes
    row = { name: "initialize", method: "::Cart#initialize", reasons: { unresolved: "first call" } }
    pending = { observations: [{ reason: "unresolved" }] }
    known = { observations: [{ reason: "reached" }, { reason: "other_owner" }] }
    isolated = lambda do |entries|
      evidence = ParameterBlockers.openings(entries)
      ParameterBlockers.isolated?(row, row[:method] => { openings: evidence })
    end
    refute isolated.call([pending] * 4)
    refute isolated.call([pending] * 3 + [known])
    assert isolated.call([pending, known])
    refute isolated.call([pending, pending.merge(unlocated: true)])
    refute isolated.call([pending.merge(unlocated: true)])
    refute isolated.call(nil)
    refute isolated.call([])
    assert ParameterBlockers.isolated?(row.merge(name: "price"), {})
    refute ParameterBlockers.isolated?(row.merge(reasons: { unresolved: true, argument: true }), {})
  end

  def test_full_slot_keeps_the_untyped_input_beside_an_open_constructor
    require_relative "full_parameter_sources"
    Dir.mktmpdir do |dir|
      FileUtils.mkdir_p(["#{dir}/lib", "#{dir}/sig/sigfactory"])
      File.write("#{dir}/lib/bin.rb", "class SpareBin; def initialize(item); end; end")
      signature = "#{dir}/sig/sigfactory/bin.rbs"
      File.write(signature, "class SpareBin\n  def initialize: (untyped item) -> void\nend\n")
      facts = Sigfactory::Facts.parse(File.read(File.expand_path("../../test/fixture/shop/.sigfactory/facts.json", __dir__)))
      at = { "line" => 1, "column" => 0 }
      call = { "start" => at, "end" => at.merge("column" => 3), "method_name" => "new", "kind" => "untyped" }
      reached = call.merge("kind" => "typed", "method_decls" => ["::SpareBin.new"],
                           "arguments" => [{ "node" => "lvar", "type" => "untyped" }])
      file = { "path" => "lib/bin.rb", "status" => "typed", "calls" => [call, reached] }
      run = -> { ParameterBlockers.full_report(dir, dir, facts, { "files" => [file] }) }
      result = run.call
      assert_equal({ "outline" => 1 }, result[:sources])
      assert_equal 1, result[:overlapping]
      assert_equal [:argument, :unresolved], result[:rows].first[:reasons].keys
      assert_equal [:required, 0], result[:rows].first[:slot]
      file["calls"] = [reached]
      assert_equal [:argument], run.call[:rows].first[:reasons].keys
      File.write(signature, "class SpareBin\n  def initialize: (untyped other) -> void\nend\n")
      assert_empty run.call[:rows]
    end
  end
end
