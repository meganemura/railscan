# Audit only. An included interface is not proof of Ruby dispatch.
require "rbs"
require "json"
require "digest"

def contracts(dir)
  direct = {}
  interfaces = Hash.new { |h,k| h[k] = [] }
  edges = Hash.new { |h,k| h[k] = [] }
  Dir["#{dir}/**/*.rbs"].sort.each do |path|
    source = File.read(path)
    stamp = [path.delete_prefix(dir + "/"), Digest::SHA256.hexdigest(source)]
    RBS::Parser.parse_signature(source).last.each do |decl|
      next unless decl.respond_to?(:members)
      owner = decl.name.to_s
      decl.members.each do |m|
        case m
        when RBS::AST::Members::Include
          edges[owner] << [m.name.to_s, stamp] if m.name.interface?
        when RBS::AST::Members::MethodDefinition
          next if m.kind == :singleton
          key = [owner, m.name.to_s]
          if RBS::AST::Declarations::Interface === decl
            interfaces[key] << [m, stamp]
          else
            direct[key] = true
          end
        end
      end
    end
  end
  lambda do |owner, name|
    next if direct[[owner,name]]
    hits = edges.fetch(owner, []).flat_map do |iface, edge|
      interfaces.fetch([iface,name], []).map { |m,file| [iface,edge,m,file] }
    end
    next unless hits.one?
    iface, edge, m, file = hits.first
    next unless m.overloads.one? && !m.overloading?
    type = m.overloads.first.method_type.type.return_type.to_s
    next if type.match?(/\b(untyped|void|bot)\b/)
    {interface: iface, result: type, include_source: edge, definition: file, line: m.location.start_line}
  end
end

base, local, slots, comparison, out = ARGV
before, after = [base, local].map { contracts(_1) }
peer = JSON.parse(File.read(comparison)).fetch("open").to_h
rows = File.readlines(slots, chomp: true)
raise unless rows.size == 943
audit = rows.filter_map do |line|
  owner, singleton, name, slot, type = line.split("\t", 5)
  next unless [singleton, slot, type] == %w[false result untyped]
  current = after.call(owner,name) or next
  key = [owner,false,name,slot]
  {key: key, previous: before.call(owner,name), current: current, peer: peer.dig(key,2)}
end
File.write(out, JSON.pretty_generate(audit))
audit.each { |r| p [r[:key].values_at(0,2), r.dig(:previous,:result), r.dig(:current,:result), r[:peer]] }
