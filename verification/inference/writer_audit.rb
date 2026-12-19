# frozen_string_literal: true
# Compare three already-generated directories. Never label an interface
# copy as another app slot. Emit missing rows and changes for human review.
require "json"
require "digest"
require "rbs"

module WriterAudit
  module_function

  def signatures(dir)
    files = Dir.glob("**/*.rbs", base: dir).sort
    raise "empty signature tree" if files.empty?
    files.to_h do |file|
      text = File.read(File.join(dir,file))
      _,_,declarations = RBS::Parser.parse_signature(text)
      rows = declarations.flat_map do |decl|
        next [] unless decl.respond_to?(:members)
        decl.members.filter_map do |m|
          next unless m.is_a?(RBS::AST::Members::MethodDefinition)
          owner = decl.name.to_s.delete_prefix("::")
          [owner,m.kind.to_s,m.name.to_s,m.location.start_line,m.location.source]
        end
      end
      [file,[Digest::SHA256.hexdigest(text),rows]]
    end
  end

  def index(files)
    files.flat_map { |file,(_,rows)| rows.map { [*_1,file] } }.group_by { _1.take(3) }
  end

  def check(*dirs)
    hashes = dirs.map { Digest::SHA256.file(File.join(_1,".sigfactory/facts.json")).hexdigest }
    raise "boot drift" unless hashes.size == 3 && hashes.uniq.one?
    facts = JSON.parse(File.read(File.join(dirs.first,".sigfactory/facts.json")))
    a,b,c = dirs.map { signatures(File.join(_1,"sig/sigfactory")) }
    raise "withdrawal mismatch" unless a == c
    raise "file set changed" unless a.keys == b.keys
    before,after = index(a),index(b)
    rows = facts.fetch("namespaces").flat_map do |ns|
      ns.fetch("defined_methods").filter_map do |m|
        next unless m["attribute_writer"] == true
        key = [ns.fetch("name"),"instance",m.fetch("name")]
        raise "invalid marker" unless !m.fetch("singleton") && m.fetch("parameters") == [["req"]] && key.last.end_with?("=")
        l,r = before.fetch(key,[]),after.fetch(key,[])
        status = if !l.one? || !r.one?
          "missing_or_multiple"
        elsif l.first[4] == r.first[4]
          "unchanged"
        elsif l.first[4].end_with?(": (untyped) ?{ (?) -> untyped } -> untyped") &&
              r.first[4].end_with?(": [Value] (Value) ?{ (?) -> untyped } -> Value")
          "identity"
        else
          "review"
        end
        {key:,status:,before:l,after:r}
      end
    end
    changed = (before.keys | after.keys).reject do |key|
      before.fetch(key,[]).map { _1[4] } == after.fetch(key,[]).map { _1[4] }
    end
    {boot: hashes.first, markers: rows.size, counts: rows.map { _1[:status] }.tally, rows:,
     additional_changes: changed - rows.map { _1[:key] }, restored:true}
  end
end
puts JSON.generate(WriterAudit.check(*ARGV)) if $PROGRAM_NAME == __FILE__
