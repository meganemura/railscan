require "json"
require "digest"
require "rbs"
require "fileutils"

saved, prior, overlay, out = ARGV
raise if File.exist?(out)
base = "#{saved}/full/sig/sigfactory"
proof = JSON.parse(File.read(overlay+".json"))
raise unless proof["verified"] == false && proof["boot"] == Digest::SHA256.file("#{saved}/full/facts.json").hexdigest
changes = proof.fetch("edits").group_by { _1.fetch("file") }.map do |file, edits|
  orig = File.read("#{base}/#{file}")
  applied = orig.dup
  edits.sort_by { -_1.fetch("offset") }.each do |edit|
    offset = edit.fetch("offset")
    raise unless applied[offset,7] == "untyped" && %w[bool bool?].include?(edit.fetch("type"))
    applied[offset,7] = edit.fetch("type")
  end
  raise unless applied == File.read("#{overlay}/#{file}")
  path = "#{prior}/#{file}"
  current = File.exist?(path) ? File.read(path) : orig
  declarations = RBS::Parser.parse_signature(current).last
  replacements = edits.map do |edit|
    owner,singleton,name = edit.fetch("key")
    defs = declarations.select { |decl| decl.respond_to?(:members) && decl.name.to_s == owner }.flat_map(&:members)
    hits = defs.grep(RBS::AST::Members::MethodDefinition).select { |m| m.name.to_s == name && m.kind == (singleton ? :singleton : :instance) }
    raise "conflict #{file} #{name}" unless hits.one? && hits.first.overloads.one?
    loc = hits.first.overloads.first.method_type.type.return_type.location
    raise "existing #{name}" unless loc.source == "untyped"
    [loc.start_pos,edit.fetch("type")]
  end
  replacements.sort.reverse_each { |pos,type| current[pos,7] = type }
  RBS::Parser.parse_signature(current)
  [file,current]
end
FileUtils.cp_r(base,out)
FileUtils.cp_r("#{prior}/.",out)
changes.each { |file,src| File.write("#{out}/#{file}",src) }
puts "#{proof["edits"].size} returns in #{changes.size} files"
