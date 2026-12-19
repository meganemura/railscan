# Replay a regenerated conditional census. Only Boolean path feasibility
# is certified by Lean. No file list or lookup closure is inferred here.
require_relative "windows"
lines = ["import Window", "open Window"]
kinds = {"nil" => ".nil", "false" => ".falsy", "truthy" => ".truthy"}
ARGF.each_line do |line|
  row = JSON.parse(line)
  path = row.fetch("path").map { |_, b| b }
  raise unless (path - [true, false]).empty? && [true, false].include?(row.fetch("safe"))
  allowed = row.fetch("allowed")
  raise unless allowed.is_a?(Array) && allowed.uniq == allowed && (allowed - kinds.keys).empty? && !path.empty?
  kinds.each do |name, tag|
    result = row.fetch("allowed").include?(name)
    lines << "example : allows #{path.inspect} #{row.fetch("safe")} #{tag} = #{result} := by decide +kernel"
  end
end
puts lines
