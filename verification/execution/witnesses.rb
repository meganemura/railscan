require_relative "slots"

# Encode text as scalar numbers so that a name or literal can never inject Lean.
def string_term(text)
  "(String.ofList [" + text.codepoints.map { |n| "Char.ofNat #{n}" }.join(",") + "])"
end

def expr_term(ir)
  n = ir.fetch("node")
  children = n.fetch("xs").map { |child| expr_term(child) }
  "(.node #{string_term(n.fetch("op"))} #{string_term(n.fetch("arg"))} [#{children.join(",")}])"
end

rows = JSON.parse(File.read(ARGV.fetch(0)))
Slots.witnesses(rows)
output = ARGV.fetch(1)
FileUtils.mkdir_p(output)
index = {}
File.open(File.join(output,"Examples.lean"),"w") do |f|
  f.puts "import Witness"
  f.puts "open Body"
  rows.each do |row|
    next unless row["synthetic"]
    digest = Digest::SHA256.hexdigest(JSON.generate(row.fetch("ir")))
    index[digest] ||= []
    index[digest] << row.slice("file","sha","start","stop","owner","singleton","name")
    next if index[digest].size > 1
    f.puts "def t#{digest} : Body.Expr := #{expr_term(row["ir"])}"
    f.puts "theorem w#{digest} : ∃ v post, Body.Allows opaqueWorld 128 t#{digest} {} (.normal v) post :="
    f.puts "  normal_exists (t := t#{digest}) (by rfl)"
  end
end
File.write(File.join(output,"index.json"),JSON.generate(index))
puts "#{index.size} IRs, #{index.values.sum(&:size)} definitions"
