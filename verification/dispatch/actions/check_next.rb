require "digest"
require "json"
# Extract ③ pd1524 b7328ff4's namespace through sound, ending before def deps.
src,ledger=ARGV
raise unless Digest::SHA256.file(src).hexdigest=="83fc0123457297f64a7dc24ef496edeea69176d391b6513bba83dcf3048b2364"
def emit(e)
  op,*args=e
  case op
  when "leaf"
    raise unless args.size==2 && args.all? { /\A[[:alnum:]:!\[\]]+\z/.match?(_1) }
    "(.leaf #{args.map(&:inspect).join(' ')})"
  when "jump","transaction","seq","choice"
    raise unless args.size==(%w[jump transaction].include?(op) ? 1 : 2)
    "(.#{op} #{args.map { emit(_1) }.join(' ')})"
  else raise
  end
end
puts File.read(src)
puts "open BlockNext"
rows=JSON.parse(File.read(ledger))["plans"].select { _1.key?("expr") }
raise if rows.empty?
rows.each_with_index do |p,i|
  types=p.fetch("type").delete_prefix("(").delete_suffix(")").split(" | ")
  raise unless types.all? { /\A[[:alnum:]:\[\]]+\z/.match?(_1) }
  puts "def expr#{i} : Expr := #{emit(p.fetch('expr'))}"
  puts "theorem exits#{i} {v : String} (h : Eval expr#{i} false v) : v ∈ #{types.inspect} := by"
  puts "  have mem := sound h"
  puts "  simp [expr#{i}, infer] at mem"
  puts "  simp only [List.mem_cons, List.not_mem_nil] "
  puts "  grind"
  puts "#print axioms exits#{i}"
end
