require_relative "gem_terminal"
require_relative "tail_sites"
tails = {}

root = Gem::Specification.find_by_name("rack","3.2.9").full_gem_path
data = File.binread(ARGV.fetch(0))
raise "selection changed" unless Digest::SHA256.hexdigest(data) == "e370ffedd7cde0ff473a42808e4f61e688cf5afd38f830a025cd186dddf2c0ff"
files,kinds,rows,pairs = {},{},[],{}
data.each_line do |line|
  id,type,site,tail = line.chomp.split("\t")
  raise "duplicate" if kinds.key?(id)
  kinds[id] = tail.split("(").first
  RBS::Parser.parse_type(type,require_eof:true)
  next if tail == "-"
  file,number = site.split(":")
  line_no = Integer(number)
  owner,sep,name = id.partition(/[.#]/)
  path = File.join(root,file)
  sha = files[file] ||= Digest::SHA256.file(path).hexdigest
  rows << {"lemma"=>id,"file"=>file,"line"=>line_no,"sha256"=>sha,
           "owner"=>owner,"singleton"=>sep==".","name"=>name,"type"=>type}
  Inventory.walk(Prism.parse_file(path).value) do |d,o,s|
    next unless d.location.start_line == line_no && d.name.to_s == name &&
      o == owner.delete_prefix("::") && s == (sep == ".")
    e = d.body
    e = e.body.last if Prism::StatementsNode === e
    kind = e ? e.class.name.split("::").last.delete_suffix("Node") : "empty"
    kind += "(#{e.name})" if kind == "Call"
    raise "tail mismatch" unless kind == tail
    tail_site = TailSites.extract(d,kinds.fetch(id),sha)
    tails[id] = tail_site if tail_site
    next unless %w[empty Call].include?(kinds[id])
    begin
      actual = Lower.new(sha).expr(d.body)
      evidence = GemTerminal.new(d.slice,sha,d.location.start_offset).evidence(name)
      pairs[id] = {actual:,evidence:}
    rescue Lower::Unsupported, Witness::Unsupported
      next
    end
  end
end
manifest = files.sort.map { |f,h| "#{f} #{h}\n" }.join
raise "library changed" unless Digest::SHA256.hexdigest(manifest) == "9e3388788d36cd0b531d56779cd72ad8bb4a28ee8467cfcd5e9792a5fef7d37f"
report = GemSites.check(root,rows)
raise unless report[:application_counts].nil?
answers = pairs.keys.zip(GemTerminal.verify(pairs.values)).to_h
raise "translation mismatch" unless answers.values.all?
counts = Hash.new { |h,k| h[k] = [0,0,0,0,0] }
report[:definitions].each do |r|
  id = r[:lemma]
  metrics = counts[kinds.fetch(id)]
  metrics[0] += 1
  metrics[1] += 1 if r[:lowered]
  metrics[2] += 1 if r[:witness]
  metrics[3] += 1 if answers[id]
  metrics[4] += 1 if r[:witness] || answers[id]
end
puts "kind,defs,lowered,previous,terminal,union"
counts.sort_by { |k,v| [-v.first,k] }.each { |k,v| puts [k,*v].join(",") }
puts ["total",*counts.values.transpose.map(&:sum)].join(",")
puts "Generated outside def: #{kinds.size - rows.size}"
bad = []
pairs.each_value do |p|
  n = p[:actual][:node]
  if n[:op] == "nil"
    bad << p.merge(actual:{node:{op:"false",arg:"",xs:[]}})
  else
    changed = Marshal.load(Marshal.dump(p))
    changed[:actual][:node][:xs][0][:node][:arg] += "0"
    bad << changed
  end
end
raise "mutation accepted" if GemTerminal.verify(bad).any?
puts "Rejected #{bad.size} mutated trees"
puts "Outer shapes only: #{tails.values.map { |x| x[:kind] }.tally}"
if ARGV[1]
  File.write(ARGV[1],JSON.pretty_generate({report:,pairs:,answers:,tails:}))
end
