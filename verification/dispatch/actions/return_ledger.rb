require "prism"
require "json"
require "rbs"
require "digest"
root,prefix,saved,overlay = ARGV
# Count explicit source parameters separately from synthetic optional RBS blocks.
rows = JSON.parse(File.read(prefix+".json"))
def sig(path,r,n)
  owner = RBS::Parser.parse_signature(File.read(path)).last.find { _1.respond_to?(:name) && _1.name.to_s == r["owner"] }
  methods = owner.members.grep(RBS::AST::Members::MethodDefinition).select { _1.name == n.name && _1.kind == (n.receiver ? :singleton : :instance) }
  raise r.inspect unless methods.one? && methods.first.overloads.one?
  methods.first.overloads.first.method_type
end
summary = rows.map do |r|
  s = File.binread("#{root}/#{r["path"]}")
  raise unless Digest::SHA256.hexdigest(s) == r["sha"]
  n = Prism.parse(s).value.breadth_first_search { Prism::DefNode === _1 && _1.name_loc.start_offset == r["byte"] }
  old = "#{saved}/full/sig/sigfactory/#{r['file']}"
  newfile = "#{overlay}/#{r['file']}"
  before,after = [old,File.exist?(newfile) ? newfile : old].map do |path|
    mt = sig(path,r,n)
    f = mt.type
    args = [*f.required_positionals,*f.optional_positionals,f.rest_positionals,*f.trailing_positionals,
            *f.required_keywords.values,*f.optional_keywords.values,f.rest_keywords].compact
    all = args.map { _1.type.to_s }
    all << (mt.block ? mt.block.location.source : "untyped") if n.parameters&.block
    raise [r,all].inspect unless all.size == (n.parameters&.compact_child_nodes&.size || 0)
    [f.return_type.to_s,*all]
  end
  before.zip(after).each do |a,b|
    next if a == "untyped" || a == b
    if ENV["PAGE_AUDIT"]
      if ENV["ENTRY"]=="callbacks" && a=="::Array[::Story] | ::Array[untyped] | nil" && b=="::Array[::Story]?"
        record=JSON.parse(File.read(ENV.fetch("ENTRY_LEDGER",overlay+".json"))).fetch("result").fetch(0)
        raise unless record.values_at("owner","name","path","byte")==r.values_at("owner","name","path","byte") && record["proof"]["calls"].size==4
        next
      end
      next if ENV["GROUP_AUDIT"] && a=="::Hash[::String, untyped] | ::Hash[untyped, untyped] | ::String | nil" && b=="::Hash[::String, ::Array[::String?]] | ::String | nil"
      next if a == "::Array[untyped]" && b.match?(/\A\[ ::Array\[::\w+\], bool \]\z/)
      next if a.include?("(?) -> untyped") && b.match?(/\A\{ \(\) -> \[::Array\[::\w+\], bool\] \}\z/)
    end
    raise [r["name"],a,b].inspect
  end
  r.slice("path","owner","name","byte","sha","reason").merge(before:,after:)
end
[:before,:after].each do |stage|
  slots = summary.map { _1[stage] }
  known = ->(v) { v != "bot" && !v.include?("untyped") && !v.include?("(?)") }
  p [stage,:exception_only,slots.count { _1.first=="bot" }] if slots.any? { _1.first=="bot" }
  p [stage,slots.size,slots.count { known.call(_1.first) },slots.flatten.count(&known),slots.flatten.size,
     slots.map { |a| a.all?(&known) ? :full : a.none?(&known) ? :none : :partial }.tally]
end
File.write(overlay+"-slots.json",JSON.pretty_generate(summary))
