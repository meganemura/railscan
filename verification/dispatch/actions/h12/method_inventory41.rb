require "prism"
require "rbs"
require "json"
root, stage = ARGV
files = JSON.parse(File.read("#{root}/#{stage}.json")).fetch("files")
defs = {}
files.each do |f|
  next unless f["kind"] == "ruby"
  queue = [Prism.parse_file("#{root}/#{f["path"]}").value]
  until queue.empty?
    n = queue.pop
    queue.concat(n.compact_child_nodes)
    next unless n.is_a?(Prism::DefNode)
    loc = [n.location.start_line, n.location.start_column]
    matches = f.fetch("results").select { |r| r["start"].values_at("line","column") == loc && r["method_name"] == n.name.to_s }
    defs[[f["path"], *loc, n.name.to_s]] = [matches.one? ? matches.first : nil, n.parameters&.block != nil]
  end
end
sigs = Hash.new { |h,k| h[k] = [] }
Dir["#{root}/sig/sigfactory/**/*.rbs"].each do |p|
  p = "tmp/pre-exits41/#{p.split("/sig/sigfactory/").last}" if stage == "spawned42" && File.exist?("tmp/pre-exits41/#{p.split("/sig/sigfactory/").last}")
  RBS::Parser.parse_signature(File.read(p)).last.each do |d|
    next unless d.respond_to?(:members)
    d.members.grep(RBS::AST::Members::MethodDefinition).each do |m|
      sigs[[d.name.to_s, m.name.to_s, m.kind == :singleton]].concat(m.overloads.map(&:method_type))
    end
  end
end
rows = defs.map do |site,(r,block)|
  key = r&.values_at("class_name","method_name","singleton")
  entries = sigs[key]
  next [site,key,"unmatched"] unless entries.one?
  entry = entries.first
  type = entry.type
  ret = type.return_type.to_s
  next [site,key,"open_shape"] unless type.respond_to?(:required_positionals)
  args = [*type.required_positionals,*type.optional_positionals,*type.trailing_positionals,
          *type.required_keywords.values,*type.optional_keywords.values,type.rest_positionals,type.rest_keywords].compact.map { |p| p.type.to_s }
  args << (entry.to_s[/\{.*\}/] || "untyped") if block
  flags = [*args,ret].map { |t| !t.match?(/\b(?:untyped|void|bot)\b/) }
  [site,key,flags.all? ? "all" : flags.any? ? "partial" : "none",ret,args]
end
p [rows.size, rows.map { |r| r[2] }.tally, rows.count { |r| r[3] && !r[3].match?(/\b(?:untyped|void|bot)\b/) }]
File.write("#{root}/#{stage}-inventory.json", JSON.pretty_generate(rows))
