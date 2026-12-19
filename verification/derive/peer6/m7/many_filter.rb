require_relative "concern_read"
dir = ARGV.fetch(0)
graph = ARGV[1] == "graph"
stem, n, size, file = graph ? ["graph",558,1042,"graph"] : ["many",367,964,"collections"]
stem, n, size, file = ["single",672,1119,"singular"] if ARGV[1] == "single"
raw = File.read("#{dir}/#{file}.rbs")
all = decode(raw)
members = RBS::Parser.parse_signature(raw).last.flat_map(&:members)
lost = JSON.load_file("#{dir}/#{stem}_lost.json")
raise unless lost.size == n && all.size == size
cases = JSON.load_file("#{dir}/#{stem}_tests.json")
lost.each_with_index do |indices,i|
  raise unless cases[i].last == indices
  lines = raw.lines
  indices.each do |j|
    loc = members.fetch(j).location
    (loc.start_line..loc.end_line).each { |n| lines[n-1] = "" }
  end
  text = lines.join
  expected = all.each_index.reject { |j| indices.include?(j) }.map { |j| all[j] }
  raise i.inspect unless decode(text) == expected
  next unless (39..41).cover?(i)
  File.write("#{dir}/#{stem}_rollback#{i}.rbs",text)
end
puts "#{n} filtered outputs reparsed"
