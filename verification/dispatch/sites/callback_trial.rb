require "open3"
require "json"
require "rbconfig"
def trial(mode,stage)
  raw,status = Open3.capture2e(RbConfig.ruby,File.join(__dir__,"domain_trial.rb"),ARGV.fetch(0),mode,stage)
  raise raw unless status.success?
  rows = raw.lines.map { JSON.parse(_1) }
  [rows.take(4).map { _1.values_at("values","counts") },rows.drop(4)]
end
base = trial("full","original")
complete = trial("full","rename")
partial = trial("partial","rename")
raise unless base == complete && base.first == partial.first
differences = base.last.zip(partial.last).reject { |x,y| x == y }
raise unless differences.size == 4
puts JSON.generate(base:base.last,partial:partial.last)
