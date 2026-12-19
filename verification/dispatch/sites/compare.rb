require "json"
require "open3"
require "rbconfig"
baseline = nil
%w[plain old new lexical].each do |mode|
  before,after = %w[original rename].map do |stage|
    out,status = Open3.capture2e(RbConfig.ruby,File.join(__dir__,"domain_trial.rb"),ARGV.fetch(0),mode,stage)
    raise out unless status.success?
    out.lines.map { JSON.parse(_1) }
  end
  raise unless before.map { _1["hi"] } == [67,79,90,99]
  snapshots = [before,after].map { |rows| rows.map { _1.values_at("input","checks") } }
  baseline = snapshots if mode == "plain"
  raise if mode == "lexical" && snapshots != baseline
  changed = before.zip(after).sum do |b,a|
    raise unless b["hi"] == a["hi"] && b["checks"].size == b["values"].size
    raise if mode == "plain" && b["counts"] != a["counts"]
    b["values"].zip(a["values"]).each_with_index.count do |(old,new),i|
      ok = b.fetch("scope").empty? && b["checks"][i] == %w[model missing]
      raise unless ok == (old == new) && ok == (mode == "plain")
      old != new
    end
  end
  raise unless changed == (mode == "plain" ? 0 : 5)
  puts JSON.generate(mode:,changed:,before:,after:)
end
