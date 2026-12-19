require "json"
require "digest"
dir = ARGV.fetch(0)
def lit(s)
  raise s.inspect unless s.is_a?(String) && s.match?(/\A[A-Za-z0-9_#?:() ,=\->.]*\z/)
  s.dump
end
def term(tree)
  raise unless tree.size == 1
  op, fields = tree.first
  order = {"leaf"=>%w[key],"ternary"=>%w[yes no],"both"=>%w[first next],
           "optional"=>%w[owner receiver result],"send"=>%w[owner receiver result],
           "assign"=>%w[rhs],"safeTap"=>%w[receiver],"savedLocal"=>%w[initial]}.fetch(op)
  raise unless order.sort == fields.keys.sort
  args = order.map { |k| String === fields[k] ? lit(fields[k]) : term(fields[k]) }
  "(Raw.#{op} #{args.join(' ')})"
end
raw = JSON.load_file("#{dir}/assoc_raw.json")
terms = raw.map { |i,e| raise unless Integer === i; "(#{i}, #{term(e)})" }
prior = File.binread("#{dir}/poly_cache.rbs")
raise unless Digest::SHA256.hexdigest(prior) == "6703dbcf61c6aee594c6b34cc855add75ef1757223209418ad667a78b6a7ca91"
full = File.binread("#{dir}/assoc_chain0.rbs")
raise unless full.start_with?(prior)
lines = full.delete_prefix(prior).split("\n",-1).map { |s| lit(s) }
File.write("#{dir}/AssocWitness.lean", <<~LEAN)
  import AssocBytes
  open AssocChain AssocLower AssocBytes
  def bodies : List (Nat × Raw) := [#{terms.join(",\n  ")}]
  def declarations : List String := [#{lines.join(",\n  ")}]
  theorem replay : AssocBytes.all headers bodies declarations = true := by decide
  theorem certificate {S : Type} {read : S → String → Value → S → Prop}
      (env : ∀ s k v t ty, baseline k = some ty → read s k v t → fits ty v) :
      Certified read headers bodies declarations := AssocBytes.file env replay
  #print axioms replay
  #print axioms certificate
LEAN
