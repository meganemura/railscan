# frozen_string_literal: true

# Lays a projection RBS (R&D3's project133 conditional.rbs) over a copy of
# a stage's signature folder. Only slots that are bare `untyped` in the
# stage take the projected type: a slot that already has the same type is
# left as it is, and one with another type is held, never overwritten, so
# a later stage cannot narrow or widen an earlier stage's decision.
# Names and blocks of the stage's own def are kept; projected positionals
# are matched by position.
#
#   ruby merge_projection.rb <projection.rbs> <stage sig dir> <new sig dir> <report.json>
require "rbs"
require "json"
require "fileutils"

proj, src, dst, report = ARGV
raise "#{dst} exists" if File.exist?(dst)
FileUtils.cp_r(src, dst)

def untyped?(t) = t.is_a?(RBS::Types::Bases::Any)

index = {}
Dir.glob("#{dst}/**/*.rbs").sort.each do |file|
  _, _, decls = RBS::Parser.parse_signature(File.read(file))
  walk = lambda do |ds|
    ds.each do |d|
      next unless d.is_a?(RBS::AST::Declarations::Class) || d.is_a?(RBS::AST::Declarations::Module)
      d.members.grep(RBS::AST::Members::MethodDefinition).each do |m|
        index[[d.name.to_s, m.kind == :singleton, m.name.to_s]] = [file, m]
      end
      walk.call(d.members)
    end
  end
  walk.call(decls)
end

out = { "applied" => [], "same" => [], "held" => [], "missing" => [] }
_, _, pdecls = RBS::Parser.parse_signature(File.read(proj))
edits = Hash.new { |h, k| h[k] = [] }
pdecls.each do |d|
  d.members.grep(RBS::AST::Members::MethodDefinition).each do |pm|
    key = [d.name.to_s, pm.kind == :singleton, pm.name.to_s]
    file, m = index[key]
    label = "#{key[0]}#{key[1] ? "." : "#"}#{key[2]}"
    unless m && m.overloads.size == 1 && pm.overloads.size == 1
      out["missing"] << label
      next
    end
    have = m.overloads.first.method_type
    want = pm.overloads.first.method_type.type
    f = have.type
    pick = lambda do |slot, old, new|
      if untyped?(old) && !untyped?(new) then out["applied"] << "#{label} #{slot}"; new
      elsif old.to_s == new.to_s || untyped?(new) then out["same"] << "#{label} #{slot}" unless untyped?(new); old
      else out["held"] << "#{label} #{slot}: #{old} vs #{new}"; old
      end
    end
    olds = f.required_positionals + f.optional_positionals
    news = want.required_positionals + want.optional_positionals
    if olds.size != news.size
      out["held"] << "#{label} arity"
      next
    end
    merged = olds.zip(news).each_with_index.map { |(o, n), i| o.map_type { pick.call("p#{i}", o.type, n.type) } }
    req = merged.first(f.required_positionals.size)
    opt = merged.drop(f.required_positionals.size)
    ret = pick.call("return", f.return_type, want.return_type)
    nf = f.update(required_positionals: req, optional_positionals: opt, return_type: ret)
    nt = have.update(type: nf)
    next if nt.to_s == have.to_s
    edits[file] << [m, nt]
  end
end
edits.each do |file, list|
  lines = File.readlines(file)
  list.each do |m, nt|
    i = m.location.start_line - 1
    raise "multi-line def #{file}:#{i + 1}" unless m.location.end_line == m.location.start_line
    head = lines[i][/\A.*?def (self\.)?#{Regexp.escape(m.name.to_s)}: /] or raise "no head #{file}:#{i + 1}"
    lines[i] = "#{head}#{nt}\n"
  end
  File.write(file, lines.join)
end
File.write(report, JSON.pretty_generate(out))
puts out.transform_values(&:size).inspect
