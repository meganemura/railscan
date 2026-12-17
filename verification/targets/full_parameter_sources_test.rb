# frozen_string_literal: true

# Saved calls and generated declarations for an invented, unloaded class.
require "minitest/autorun"
require "tmpdir"
require_relative "full_parameter_sources"

class FullParameterSourcesTest < Minitest::Test
  def test_join_by_owner_kind_and_position
    Dir.mktmpdir do |dir|
      FileUtils.mkdir_p(["#{dir}/lib", "#{dir}/sig/sigfactory"])
      File.write("#{dir}/lib/bin.rb", <<~RUBY)
        class SpareBin
          private def fill(item, count: nil); end
        end
      RUBY
      facts = Sigfactory::Facts.parse(File.read(File.expand_path("../../test/fixture/shop/.sigfactory/facts.json", __dir__)))
      file = { "path" => "lib/bin.rb", "status" => "typed", "calls" => [] }
      run = lambda do |owner, args|
        File.write("#{dir}/sig/sigfactory/bin.rbs", "class #{owner}\n  private def fill: (#{args}) -> void\nend\n")
        FullParameterSources.replay(dir, dir, facts, { "files" => [file] })[:replayed_refusals]
      end
      args = "untyped item, ?count: untyped"
      rows = run.call("SpareBin", args)
      assert_equal %w[item count], rows.map { _1[:parameter] }
      assert rows.all? { _1[:refusal] }
      assert_empty run.call("OtherBin", args)
      assert_empty run.call("SpareBin", "untyped other, ?count: untyped")
      assert_empty run.call("SpareBin", "untyped item, count: untyped")
      assert_empty run.call("SpareBin", "String item, ?count: Integer")
      file["status"] = "unread"
      assert_raises(RuntimeError) { run.call("SpareBin", args) }
    end
  end

  def test_compare_needs_the_same_slot_and_an_independent_decision
    Dir.mktmpdir do |dir|
      FileUtils.mkdir_p(["#{dir}/lib", "#{dir}/sig/sigfactory"])
      File.write("#{dir}/lib/bin.rb", "class SpareBin; private def fill(item); end; end")
      File.write("#{dir}/sig/sigfactory/bin.rbs", "class SpareBin\n private def fill: (untyped item) -> void\nend")
      row = { method: "::SpareBin#fill", path: "lib/bin.rb", slot: [:required, 0], parameter: "item",
              status: "outline", first: "unchecked", reasons: { unresolved: "unchecked", argument: ["unknown"] } }
      replay = { full: FullParameters.count(dir), rows: [row] }
      direct = { "owner" => "::SpareBin", "method" => "fill", "parameter" => "item", "type" => nil, "reason" => "unchecked" }
      read = ->(*records) { FullParameterSources.compare(dir, replay, records).fetch(:rows).first }
      assert_equal "missing", read.call[:status]
      assert_equal "missing", read.call(direct, direct)[:status]
      assert_equal "missing", read.call(direct.merge("parameter" => "other"))[:status]
      assert_equal "same", read.call(direct)[:status]
      changed = read.call(direct.merge("reason" => "open"))
      assert_equal "different", changed[:status]
      assert_equal row[:reasons], changed[:replay_reasons]
      assert_equal "open", changed[:direct_first]
      assert_equal replay[:full][:slot_ids].first, changed[:id]
      File.open("#{dir}/lib/bin.rb", "a") { _1.puts " " }
      assert_equal "missing", FullParameterSources.compare(dir, replay, [direct])[:status]
      assert_equal "missing", FullParameterSources.measure(dir, { "types_from_bodies" => false }, [direct])[:status]
    end
  end
end
