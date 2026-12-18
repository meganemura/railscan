# frozen_string_literal: true

# Writes one TSV row per slot of derived.rb's table (the 901 own methods,
# their result and named parameters) with the type the final RBS of a
# stage gives it, and the file and line of the def, so a reader without
# the run folder can compare stages slot by slot.
#
#   ruby slot_table.rb <facts.json> <sig dir>
require_relative "../rails_axioms/sig_count"

facts = JSON.parse(File.read(ARGV.fetch(0)))
dir = ARGV.fetch(1)
places = {}
Dir.glob("#{dir}/**/*.rbs").sort.each do |file|
  _, _, decls = RBS::Parser.parse_signature(File.read(file))
  walk = lambda do |ds, prefix|
    ds.each do |d|
      next unless d.is_a?(RBS::AST::Declarations::Class) || d.is_a?(RBS::AST::Declarations::Module)
      name = d.name.absolute? ? d.name.to_s : "#{prefix}::#{d.name}"
      d.members.grep(RBS::AST::Members::MethodDefinition).each do |m|
        (m.kind == :singleton_instance ? [false, true] : [m.kind == :singleton]).each do |s|
          places[[name, s, m.name.to_s]] = "#{file.delete_prefix("#{dir}/")}:#{m.location.start_line}"
        end
      end
      walk.call(d.members, name)
    end
  end
  walk.call(decls, "")
end
rbs = SigCount.methods(dir)
puts %w[owner singleton name slot type place].join("\t")
facts.fetch("namespaces").each do |ns|
  owner = "::#{ns.fetch("name")}"
  ns.fetch("defined_methods").each do |m|
    key = [owner, m.fetch("singleton"), m.fetch("name")]
    sig = rbs[key]
    place = places[key] || "-"
    puts [*key, "return", sig ? sig["result"].to_s : "-", place].join("\t")
    m.fetch("parameters").each do |kind, n|
      next if kind == "block" || n.nil?
      t = sig && sig["params"][n.to_s]
      puts [*key, n, t ? t.to_s : "-", place].join("\t")
    end
  end
end
