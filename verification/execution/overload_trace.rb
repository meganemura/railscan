require_relative "nil_sites"
require "rbs"

# Input file:line coordinates are supplied by the caller, never compiled
# into the checker. This is a local syntactic slice, not a taint proof.
root,dir,*positions=ARGV
raise unless positions.any?
manifest = File.readlines("#{dir}/SHA256SUMS").to_h { |l| h,f=l.split; [f,h] }
tables = manifest.to_h do |name,sha|
  data = File.binread(File.join(dir,name))
  raise unless Digest::SHA256.hexdigest(data)==sha
  [name,data.lines.drop(1).map { |l| l.chomp.split("\t") }]
end
tables.each do |name,rows|
  p [name,rows.size,rows.select { |r| r[4].include?("BigDecimal") }.map { |r| r.first(4) }]
end
covered = []
positions.group_by { _1.split(":").first }.each do |file,locs|
  lines = locs.map { Integer(_1.split(":").last) }
  tree = Prism.parse_file(File.join(root,file))
  raise unless tree.success?
  Inventory.walk(tree.value) do |d,owner,side|
    wanted = lines.select { |i| d.location.start_line <= i && i <= d.location.end_line }
    next if wanted.empty?
    parent = {}
    nodes = []
    Inventory.nodes(d.body) do |n|
      nodes << n
      n.compact_child_nodes.each { |x| parent[x] = n }
    end
    adds = nodes.select do |n|
      wanted.include?(n.location.start_line) &&
        ((Prism::CallNode === n && n.name == :+) ||
        (Prism::LocalVariableOperatorWriteNode === n && n.binary_operator == :+))
    end
    raise if adds.empty?
    covered.concat(adds.map { |op| "#{file}:#{op.location.start_line}" })
    raise unless d.parameters.nil?
    places = tables.transform_values do |rows|
      slots = rows.select { |r| r.first(3) == ["::"+owner,side.to_s,d.name.to_s] }
      raise unless slots.one? && slots.first[3] == "return"
      RBS::Parser.parse_type(slots.first[4],require_eof:true).to_s
    end
    puts JSON.generate(owner:owner,name:d.name,types:places)
    adds.each do |n|
      path = []
      child = n
      while (a = parent[child])
        if Prism::CallNode === a
          path << [a.name,a.receiver.equal?(child) ? "receiver" : "other"]
        elsif Prism::LocalVariableWriteNode === a
          path << [:local,a.name]
        else
          path << a.type
        end
        child = a
      end
      puts JSON.generate(line:n.location.start_line,form:n.type,path:path)
    end
    p [:last,d.body.body.last.name,:explicit_returns,nodes.grep(Prism::ReturnNode).map { |n| n.arguments&.arguments&.first&.type }]
  end
end
raise "missing or stale locations" unless positions.sort == covered.uniq.sort
