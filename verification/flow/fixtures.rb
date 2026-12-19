# frozen_string_literal: true

require_relative "wire"
require "digest"

source = File.binread(File.join(__dir__, "../permit/permit_paths.txt"))
sha = Digest::SHA256.hexdigest(source)
raise "source changed" unless sha == "1a94f9c45b552967c6e725cfc65a5c41c7c453e6d8f966da15869bff7ac06560"
base = { "site" => "PermitPathController", "write" => "literal",
         "caller_sha" => sha, "helper_sha" => sha,
         "install" => [149, 166], "clean" => [171, 176], "permit" => [103, 120],
         "context" => "load.base", "reach" => "live" }
child = base.merge("site" => "OtherWriterController", "context" => "load.child")
normal = base.merge("site" => "InheritedController", "context" => "load.normal")
row = ->(o) { { "origin" => o, "proved" => PermitCheck::NEEDS } }
proposal = ->(xs) { { "listed" => xs, "rows" => xs.map { row.call(_1) } } }
dir = ARGV.fetch(0)
save = ->(file, obj) { File.write(File.join(dir, file), JSON.pretty_generate(obj)) }
save.call("parent.json", [base])
save.call("independent.json", [base, child])
save.call("parent-only.json", proposal.call([base]))
File.write(File.join(dir, "candidate.rbs"), Wire::RBS_TEXT)
puts "import Inventory", "open Permit.Inventory"
test = lambda do |name, expected, inputs, evidence|
  term = Wire.term(inputs, evidence, Wire::RBS_TEXT)
  puts "theorem #{name} : #{term} = #{expected} := by decide +kernel"
end
test.call("ordinary", true, [base, normal], proposal.call([base, normal]))
test.call("lostWriter", false, [base, child], proposal.call([base]))
missing = proposal.call([base, child])
missing["rows"].last["proved"] = PermitCheck::NEEDS - ["setter"]
test.call("writer", false, [base, child], missing)
test.call("unknown", false, [base, child.merge("reach" => "unknown")],
          proposal.call([base, child.merge("reach" => "unknown")]))
dead = child.merge("reach" => "dead")
test.call("provedDead", true, [base, dead], proposal.call([base]).merge("listed" => [base, dead]))
test.call("shift", false, [base], proposal.call([base.merge("permit" => [104, 120])]).merge("listed" => [base]))
test.call("wrongBinding", false, [base], proposal.call([base.merge("context" => "eval.other")]).merge("listed" => [base]))
test.call("dup", false, [base, base], proposal.call([base, base]))
