# frozen_string_literal: true

require "json"

# Compare by occurrence, including repeated diagnostics with the same
# source location. No change in the untyped count is an improvement here.
module ScopeDelta
  module_function

  def evidence(result)
    files = result.fetch("files")
    raise "missing sources" unless files.size == 43 && files.all? { _1["status"] == "typed" }
    calls = []
    diagnostics = []
    files.each do |file|
      path = file.fetch("path")
      file.fetch("calls").each do |call|
        calls << [path, *call.values_at("start", "end", "method_name", "kind", "method_decls", "return_type")]
      end
      file.fetch("diagnostics").each { diagnostics << [path, _1] }
    end
    raise "changed denominator" unless calls.size == 314
    [calls, diagnostics]
  end

  def difference(left, right)
    other = right.tally
    left.reject do |item|
      next false unless other.fetch(item, 0).positive?
      other[item] -= 1
      true
    end
  end

  def compare(before, after)
    raise "checker absent" unless before.keys.sort == %w[Sigfactory::Project Sigfactory::ScarpProject] &&
                                  before.keys.sort == after.keys.sort
    before.to_h do |checker, old|
      a, d = evidence(old)
      b, e = evidence(after.fetch(checker))
      removed, added = difference(a, b), difference(b, a)
      raise "unexpected changes" unless removed.one? && added.one?
      path, start, _, name, kind, origins, type = added.first
      raise "wrong target" unless path == "app/models/order.rb" && start == { "line" => 21, "column" => 23 } &&
        name == "order" && kind == "typed" && origins == ["::Order::ActiveRecord_Relation#order"] &&
        type == "::Order::ActiveRecord_Relation" && added.first.take(4) == removed.first.take(4) &&
        removed.first[4] == "no_method"
      dropped = difference(d, e)
      raise "new diagnostic" unless difference(e, d).empty?
      raise "unrelated diagnostic" unless dropped.map { _1.last.fetch("code") }.sort ==
        %w[Ruby::NoMethod Ruby::UndeclaredMethodDefinition] &&
        dropped.all? { |file, item| file == path && item.dig("start", "line") == 21 }
      [checker, { calls: [a, b].map { |rows| rows.map { _1[4] }.tally },
                  diagnostics: [d, e].map { |rows| rows.map { _1.last.fetch("code") }.tally } }]
    end
  end
end

puts JSON.pretty_generate(ScopeDelta.compare(*JSON.parse(File.read(ARGV.fetch(0))))) if $PROGRAM_NAME == __FILE__
