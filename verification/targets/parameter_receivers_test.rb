# frozen_string_literal: true

# Exercise the comparison on saved shop calls, without booting an app.
require "minitest/autorun"
require "hegel"
require "tmpdir"
require_relative "parameter_receivers"

class ParameterReceiversTest < Minitest::Test
  include Hegel::Syntax::Methods
  Reader = ParameterReceivers

  def references(text)
    Dir.mktmpdir do |dir|
      path = "#{dir}/order.rb"
      File.write(path, text)
      Reader.references(path)
    end
  end

  def test_block_locals_hide_parameters_and_writes_mix_the_evidence
    assert_empty references("def pack(box); items.each { |box| box.size }; end")
    refute references("def pack(box); box = gift; box.size; end").values.first[3]
    refute references("def pack(box); box.size if box; end").values.first[3]
    assert_equal ["keyword", "box"], references("def pack(box:) = box.size").values.first[1]
  end

  def test_only_one_matching_declaration_links_the_receiver
    key, reference = references("def pack(box) = box.size").first
    site = ["order.rb", *key]
    first, last = reference.last
    context = { "self_type" => "::Order", "class_name" => "::Order", "method_name" => "pack" }
    old = { "kind" => "untyped", "receiver" => { "node" => "lvar" },
            "receiver_chain" => [{ "start" => first, "end" => last, "context" => context }] }
    current = { "kind" => "typed", "receiver_type" => "::String" }
    row = { "method" => "::Order#pack", "slot" => ["required", 0], "off" => { "status" => "untyped" },
            "on" => { "status" => "typed", "type" => "::String" } }
    decision = { "owner" => "::Order", "method" => "pack", "parameter" => "box", "type" => "::String" }
    Hegel.test(test_cases: 30, seed: 4) do |tc|
      count = tc.draw(integers(min_value: 0, max_value: 4))
      data = { "slots" => [row] * count, "decisions" => { "accepted" => [decision] } }
      status = Reader.classify(site, [[site, old]], [[site, current]], reference, data)
      assert_equal(count == 1 ? "matched" : "missing", status[:status])
    end
    data = { "slots" => [row], "decisions" => { "accepted" => [decision] } }
    current["receiver_type"] = "::Array"
    assert_equal "mixed", Reader.classify(site, [[site, old]], [[site, current]], reference, data)[:status]
    row["on"]["status"] = "missing"
    assert_equal "missing", Reader.classify(site, [[site, old]], [[site, current]], reference, data)[:status]
  end

  def test_absent_run_has_no_count
    Dir.mktmpdir { |dir| assert_equal({ status: "missing" }, Reader.report(dir)) }
  end
end
