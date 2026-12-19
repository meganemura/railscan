# frozen_string_literal: true
require "json"

# Verify equality of observed deltas rather than adding counters.
module ProbeInteractions
  module_function
  def index(audit)
    table = {}
    audit.fetch("changes").each do |kind,rows|
      rows.each do |key,before,after|
        raise "duplicate span" if table.key?(key)
        table[key] = [kind,before,after]
      end
    end
    table
  end

  def compare(left,right,joint)
    raise "different paired coverage" unless [left,right,joint].map { _1.fetch("count") }.uniq.one?
    raise "unmatched sites changed" unless [left,right,joint].flat_map { _1.values_at("unmatched_before","unmatched_after") }.uniq.one?
    a,b,c = [left,right,joint].map { index(_1) }
    keys = a.keys | b.keys | c.keys
    keys.group_by do |k|
      if a.key?(k) && b.key?(k)
        a[k]==b[k] && b[k]==c[k] ? :shared : :conflict
      elsif !c.key?(k)
        :lost
      elsif !a.key?(k) && !b.key?(k)
        :joint_only
      elsif c[k] != (a[k] || b[k])
        :changed
      else
        a.key?(k) ? :left : :right
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  out,*paths = ARGV
  reports = paths.map do |base|
    [JSON.parse(File.read(base+".json")).fetch("boot"),JSON.parse(File.read(base+"-audit.json"))]
  end
  raise "boot" unless reports.map(&:first).uniq.one?
  groups = ProbeInteractions.compare(*reports.map(&:last))
  puts groups.transform_values(&:size)
  File.write(out,JSON.pretty_generate(boot:reports.first.first,groups:groups))
end
