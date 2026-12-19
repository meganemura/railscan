# frozen_string_literal: true

require_relative "check"
require "digest"

source = File.read(ARGV.fetch(0))
sha = Digest::SHA256.hexdigest(source)
raise "different 1523 source" unless sha == "1a94f9c45b552967c6e725cfc65a5c41c7c453e6d8f966da15869bff7ac06560"
scope = { "owner" => "PermitPathController", "caller" => "known_hash" }
literal = { "site" => "#{sha}:base:known_hash", "write" => "literal" }
other = literal.merge("site" => "#{sha}:child:known_hash")
facts = PermitCheck::NEEDS.to_h { [_1, "proved"] }
rbs = "class PermitPathController\n  def known_hash: () -> ::ActionController::Parameters\nend\n"
row = scope.merge(literal, "facts" => facts)
second = row.merge(other)
cases = []
test = lambda do |expected, paths, rows, app = scope, text = rbs|
  expr = PermitCheck.render(app.merge("paths" => paths), rows, text)
  cases << "theorem case#{cases.size} : #{expr} = #{expected} := by decide +kernel"
end
test.call(true, [literal], [row])
test.call(true, [literal, other], [second, row])
test.call(false, [], [])
test.call(false, [literal, other], [row])
test.call(false, [literal, other], [second])
test.call(false, [literal], [row.merge("caller" => "clean")])
test.call(false, [literal], [row.merge("owner" => "Other")])
test.call(false, [literal], [row], scope, rbs.sub("Parameters", "String"))
test.call(false, [literal], [row], scope, rbs.sub("known_hash", "clean"))
PermitCheck::NEEDS.each do |key|
  test.call(false, [literal], [row.merge("facts" => facts.except(key))])
end
test.call(false, [literal], [row.merge("facts" => facts.merge("noRefinement" => "unknown"))])
test.call(false, [literal], [row.merge("facts" => facts.merge("permit" => "displaced"))])
%w[external callback].each do |kind|
  foreign = { "write" => kind, "site" => "#{sha}:base:#{kind}" }
  # Even a proposer claiming every flag cannot rescue these paths.
  [ [foreign], [literal, foreign], [foreign, literal] ].each do |paths|
    test.call(false, paths, paths.map { row.merge(_1) })
  end
end
%w[external unknown_write].zip(%w[external callback]).each do |name, kind|
  target = scope.merge("caller" => name)
  branch = { "site" => "#{sha}:base:#{name}", "write" => kind }
  test.call(false, [branch], [row.merge(target).merge(branch)], target, rbs.sub("known_hash", name))
end
PermitCheck.check(cases + ["#check fun (w : World Nat) => sound w case0"])
puts "#{cases.size} decisions checked"
