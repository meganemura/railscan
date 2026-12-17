# frozen_string_literal: true

require "minitest/autorun"
require_relative "own_results"
require_relative "format_bindings"

class FormatBindingsTest < Minitest::Test
  Pass = OwnResults::FormatBindings

  def document(source)
    calls = []
    Prism.parse(source).value.breadth_first_search do |node|
      if node.is_a?(Prism::CallNode) && node.block
        entry = { "method_name" => node.name.to_s, "node" => "block",
                  "start" => Pass.position(node.location).first, "end" => Pass.position(node.message_loc).last }
        if node.receiver
          first, last = Pass.position(node.receiver.location)
          entry.merge!("kind" => "untyped", "receiver_type" => "untyped",
                       "receiver_chain" => [{ "node" => "lvar", "start" => first, "end" => last }])
        else
          entry.merge!("kind" => "typed", "receiver_type" => "self", "self_type" => "::Orders",
                       "method_decls" => ["::ActionController::MimeResponds#respond_to"])
        end
        calls << entry
      end
      false
    end
    { "files" => [{ "path" => "orders.rb", "calls" => calls, "diagnostics" => [] }] }
  end

  def candidates(body, parameter: "", method: "respond_to")
    source = "class Orders; def index(#{parameter}); #{method} do |f|; #{body}; end; end; end"
    Dir.mktmpdir do |dir|
      File.write("#{dir}/orders.rb", source)
      doc = document(source)
      yield doc["files"].first["calls"] if block_given?
      Pass.candidates(dir, doc)
    end
  end

  def test_one_source_for_two_reads
    assert_equal %w[html json], candidates("f.html {}; f.json { render }").fetch("::Orders").map(&:last)
  end

  def test_reject_other_paths_and_scopes
    ["f = input if ok; f.html {}", "f.html {}; f = input; f.json {}", "f.html { f.json {} }",
     "f.html { items.each { |f| f.json {} } }", "begin; f.html {}; rescue; f.json {}; end",
     "f.html { binding.local_variable_set(:f, input) }", "f.html { f = input }; f.json {}",
     "f.html {} if ok", "f&.html {}", "f.html(input) {}"].each do |body|
      assert_empty candidates(body), body
    end
    assert_empty candidates("f.html {}", parameter: "f")
    assert_empty candidates("f.html {}", method: "external")
  end

  def test_reject_wrong_method_or_position
    assert_empty(candidates("f.html {}") { _1.first["method_decls"] = ["::Orders#respond_to"] })
    assert_empty(candidates("f.html {}") { _1.last["receiver_chain"].first["end"]["column"] += 1 })
  end

  def test_only_expected_gain
    before = document("respond_to { |f| f.html {}; f.json {} }")
    after = JSON.parse(JSON.generate(before))
    calls = after["files"].first["calls"]
    sites = calls.drop(1).map { ["orders.rb", *_1.values_at("start", "end", "method_name")] }
    calls.drop(1).each { _1["kind"] = "typed" }
    assert Pass.exact?(before, after, sites)
    refute Pass.exact?(before, after, sites.take(1))
    calls.first["kind"] = "untyped"
    refute Pass.exact?(before, after, sites)
    calls.first["kind"] = "typed"
    after["files"].first["diagnostics"] << { "message" => "new" }
    refute Pass.exact?(before, after, sites)
  end
end
