# frozen_string_literal: true

require "json"
require "digest"
require "prism"
require_relative "diagnostic_delta"

app,comparison,out,*pairs = ARGV
raise unless pairs.size.positive? && pairs.size.even?
rows = JSON.parse(File.read(comparison)).fetch("rows")
targets = rows.select { %w[return elements scope_inputs scope_arity generic_writer].include?(_1["status"]) }.to_h do |r|
  owner,kind,name = r.fetch("key")
  ["::#{owner}#{kind == 'singleton' ? '.' : '#'}#{name}",r.fetch("key")]
end
reasons = []
pairs.each_slice(2) do |left,right|
  base,trial = [left,right].map { JSON.parse(File.read(_1)) }
  changes = RailsFacts::DiagnosticDelta.compare(base,trial)[:changes]
  alerts = changes[:added].map { |path,pos,code,_| [path,pos,code] }
  %i[lost_declaration changed_concrete positions].each do |category|
    alerts.concat(changes[category].map { |key,*| [key[0],key[1],category] })
  end
  calls = base.fetch("calls").group_by(&:first)
  alerts.group_by(&:first).each do |path,events|
    raise unless base["sources"][path] == Digest::SHA256.file(File.join(app,path)).hexdigest
    nodes = [Prism.parse_file(File.join(app,path)).value]
    nodes.each { nodes.concat(_1.compact_child_nodes) }
    events.each do |_,pos,why|
      line = pos.fetch("line")
      fn = nodes.grep(Prism::DefNode).select { _1.location.start_line <= line && line <= _1.location.end_line }.min_by { _1.location.length }
      possible = calls.fetch(path,[]).flat_map do |_,start,_,_,decls,_|
        next [] unless start["line"].between?(fn&.location&.start_line || line,line)
        next [] if ENV["BEFORE_COLUMN"] == "1" && start["line"] == line && start["column"] > pos["column"]
        (Array(decls) & targets.keys).map { [start["line"],_1] }
      end
      # Temporal proximity proposes a withdrawal; only a new check can accept it.
      closest = possible.map(&:first).max
      keys = possible.select { _1.first == closest }.map { targets.fetch(_1.last) }.uniq
      reasons << {checker:base["checker"],path:,pos:,why:,keys:}
    end
  end
end
held = reasons.flat_map { _1[:keys] }.uniq.sort
File.open(out,"wx") { _1.write(JSON.pretty_generate({held:,reasons:})) }
p held
