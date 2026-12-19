require_relative "concern_read"
dir = ARGV.fetch(0)
base = File.read("#{dir}/scheduled.rbs")
raise unless Digest::SHA256.hexdigest(base) == "c17cfcc997b8b784cda18b68e9f62c326531fc0026ecdde49d85c5fcbe873682"
fs = JSON.load_file("#{dir}/assoc.json")
expected = fs.flat_map do |f|
  t = "::#{f.fetch('target')}"
  types = ["() -> #{t}?", "(#{t}?) -> #{t}?", "() -> #{t}?", *Array.new(3, "() -> #{t}"), "() -> false", "() -> bool?", "() -> bool"]
  f.fetch("names").zip(types).reject { |n, _| f.fetch("blocked").include?(n) }.map { |name, ty| ["::#{f.fetch('owner')}", name, :instance, [ty]] }
end
shells = fs.map { |f| f.fetch("target") }.uniq.sort.map { |t| "class ::#{t}\nend\n" }.join
path = "#{dir}/related.rbs"
raw = File.read("#{dir}/assoc.rbs")
raise unless decode(raw) == expected
common = decode(base) & expected
raise common.inspect unless common == [["::Comment","hat_previously_changed?",:instance,["() -> bool"]]]
lines = raw.lines
RBS::Parser.parse_signature(raw).last.each do |decl|
  decl.members.each do |m|
    key = [decl.name.to_s, m.name.to_s, m.kind, m.overloads.map { |o| o.method_type.to_s }]
    next unless common.include?(key)
    raise unless m.location.start_line == m.location.end_line
    lines[m.location.start_line - 1] = ""
  end
end
raw = lines.join
expected -= common
File.write(path, base + shells + raw)
actual = decode(File.read(path))
raise unless actual == decode(base) + expected
dup = actual.group_by { |r| r.take(3) }.select { |_, rs| rs.size > 1 }
raise dup.inspect unless dup.empty?
p [fs.size, fs.map { |f| f["owner"] }.uniq.size, actual.size]

# Compare the local generated delta, before merging any duplicate sources.
all = decode(File.read("#{dir}/assoc.rbs"))
cuts = 0
fs.each_with_index do |fact, i|
  size = (fact.fetch("names") - fact.fetch("blocked")).size
  rows = all.shift(size)
  rows.each_index do |j|
    kept = rows.dup
    kept.delete_at(j)
    raise [i,j].inspect unless decode(File.read("#{dir}/loss-#{i}-#{j}.rbs")) == kept
    cuts += 1
  end
end
raise unless all.empty? && cuts == 593
p local_cuts: cuts
