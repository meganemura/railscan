require_relative "normal_predicate"
cases = {
  "return false if cond; x.present?" => "bool",
  "return unless cond; x.present?" => "bool?",
  "x && x.present?" => "bool?",
  "x || x.present?" => nil,
  "x&.empty?" => "bool?",
  "x&.empty? || false" => "bool",
  "x.present? && x" => nil,
  "if x; false; elsif y; true; end" => "bool?",
  "return false if x; unknown" => nil,
  "x.present? rescue nil" => nil,
  "begin; true; ensure; return x; end" => nil,
  "items.any? { return 2 }" => nil,
  "false && unknown" => "bool",
  "true || unknown" => "bool",
  "unknown && false" => "bool?",
  "case x; when 1; true; else raise; end" => "bool",
  "case x; when 1; false; end" => "bool?",
  "case x; when 1; false; else unknown; end" => nil,
  "case x; when 1; false; else object.raise; end" => nil,
  "return false; true" => "bool"
}
cases.each do |body,expected|
  tree = Prism.parse("def probe; #{body}; end")
  raise body unless tree.success?
  proof = NormalPredicate.new.derive(tree.value.statements.body.first)
  raise body unless proof&.fetch(:type) == expected
end
guard = Prism.parse("def probe; case x; when 1; true; else raise; end; end").value.statements.body.first
raise if NormalPredicate.new([:raise]).derive(guard)
puts "#{cases.size} expression checks"
ARGV.each_slice(2) do |full, revoked|
  a,b = [full,revoked].map { JSON.parse(File.read(_1)) }
  raise unless a["boot"] == b["boot"] && a["revoke"].empty? && b["revoke"]==["present?"]
  keep = a["edits"].reject { |r| r["uses"].any? { _1[1]=="present?" } }
  raise unless (keep - b["edits"]).empty?
  weaker = b["edits"] - keep
  weaker.each do |edit|
    old = a["edits"].find { _1["key"] == edit["key"] }
    raise unless old.fetch("type") == "bool" && edit["type"] == "bool?"
    raise if edit["uses"].any? { _1[1]=="present?" }
  end
  puts "weakened #{weaker.size}"
  puts "#{full} retained #{keep.size}/#{a["edits"].size}"
end
