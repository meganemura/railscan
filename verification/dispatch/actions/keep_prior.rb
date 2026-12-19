require "json"
require "fileutils"
require "rbs"
ledger, combined, out = ARGV
raise if File.exist?(out)
expected = {}
JSON.parse(File.read(ledger)).fetch("records").each do |r|
  if ENV["DROP_BLOCKS"] && r["slots"].any? { _1["role"] == "block_parameter_node" && _1["state"] == "conditional" }
    expected[[*r.fetch("key").last(2),r.fetch("kind")]] = :block
    next
  end
  slot = r.fetch("slots").first
  next unless slot["state"] == "conditional" && slot["original"] != "untyped"
  expected[[*r.fetch("key").last(2),r.fetch("kind")]] = slot
end
seen = []
FileUtils.cp_r(combined,out)
Dir.glob("#{out}/**/*.rbs").each do |file|
  src = File.read(file)
  edits = []
  RBS::Parser.parse_signature(src).last.each do |decl|
    next unless decl.respond_to?(:members)
    decl.members.grep(RBS::AST::Members::MethodDefinition).each do |m|
      key = [decl.name.to_s,m.name.to_s,m.kind.to_s]
      next unless slot = expected[key]
      raise if seen.include?(key) || !m.overloads.one?
      seen << key
      if slot == :block || (ENV["DROP_BLOCKS"] && ENV["DROP_REFINED_METHODS"])
        base = File.read(File.join(ENV.fetch("DROP_BLOCKS"),file.delete_prefix(out+"/")))
        ds = RBS::Parser.parse_signature(base).last.select { |d| d.respond_to?(:members) && d.name.to_s == key.first }
        ms = ds.flat_map(&:members).grep(RBS::AST::Members::MethodDefinition).select { |v| v.name == m.name && v.kind == m.kind }
        raise unless ms.one? && ms.first.overloads.one?
        loc = m.overloads.first.method_type.location
        edits << [loc.start_pos,loc.end_pos,ms.first.overloads.first.method_type.location.source,true]
        next
      end
      ret = m.overloads.first.method_type.type.return_type
      raise key.inspect unless ret == RBS::Parser.parse_type(slot.fetch("type"))
      edits << [ret.location.start_pos,ret.location.end_pos,slot.fetch("original")]
    end
  end
  next if edits.empty?
  edits.sort.reverse_each { |a,b,t,whole| src[a...b] = whole ? t : "(#{t})" }
  RBS::Parser.parse_signature(src)
  File.write(file,src)
end
raise unless seen.sort == expected.keys.sort
p seen
